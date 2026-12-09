//! 一步步测连一个站点的域名，每步记结果和用时，哪步没通就停：
//! 直连时连 Cloudflare 节点；照系统网络时问系统 DNS、连它给的地址（系统设了 HTTP 代理时经它连）；走 App 代理时连代理、请它接到站点。
//! 之后都是握手（直连用 ECH 加密域名）、请求首页

use std::future::Future;
use std::net::{IpAddr, SocketAddr};
use std::sync::Arc;
use std::time::{Duration, Instant};

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use rustls::client::EchStatus;
use rustls::pki_types::ServerName;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
use tokio::net::{TcpStream, lookup_host};
use tokio::time::timeout;
use tokio_rustls::TlsConnector;

use crate::failure::Failure;
use crate::tls;

const HTTPS_PORT: u16 = 443;
/// 代理和站点回的第一行、整个回复头最长多少字节，超过就不是正常的 HTTP 回复
const STATUS_LINE_MAX: usize = 1024;
const HEAD_MAX: usize = 8192;

/// 连一个域名的几步，和 `seekx_tls.h` 的 `SeekxStep` 一一对应，按先后排
#[repr(u32)]
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Step {
    Dns = 0,
    ProxyConnect,
    ProxyTunnel,
    Tcp,
    Tls,
    Http,
}

/// 测连接时怎么连
pub enum Route {
    /// 连 Cloudflare 节点 node，握手用 ech 把域名加密
    Direct { node: IpAddr, ech: Vec<u8> },
    /// 问系统 DNS；proxy 是系统设的 HTTP 代理
    System { proxy: Option<(String, u16)> },
    HttpProxy(Proxy),
    SocksProxy(Proxy),
}

/// App 代理：地址、端口，要登录时的用户名和密码
pub struct Proxy {
    pub host: String,
    pub port: u16,
    pub login: Option<(String, String)>,
}

pub struct Spec {
    pub host: String,
    pub route: Route,
    /// 请求首页时带的头
    pub headers: Vec<(String, String)>,
    /// 测到这一步为止
    pub last: Step,
    /// 每一步最多等多久
    pub limit: Duration,
}

/// 一步的结果：status 是首页的状态码，encrypted 是握手时域名用 ECH 加密了，address 是系统 DNS 给的地址
pub struct Outcome {
    pub step: Step,
    pub failure: Failure,
    pub ms: u32,
    pub status: u16,
    pub encrypted: bool,
    pub address: Option<String>,
}

impl Outcome {
    fn new(step: Step, failure: Failure, ms: u32) -> Outcome {
        Outcome { step, failure, ms, status: 0, encrypted: false, address: None }
    }
}

/// 照 spec 一步步测，返回走到的每一步
pub async fn run(spec: Spec) -> Vec<Outcome> {
    let mut steps = Vec::new();
    walk(&spec, &mut steps).await;
    steps
}

/// 一步步往下测，每步的结果加进 steps；没通或者测完最后一步时停下（返回 None）
async fn walk(spec: &Spec, steps: &mut Vec<Outcome>) -> Option<()> {
    let limit = spec.limit;
    let stream = match &spec.route {
        Route::Direct { node, .. } => attempt(steps, Step::Tcp, limit, connect(SocketAddr::new(*node, HTTPS_PORT))).await?,
        Route::System { proxy } => {
            let address = resolve(spec, steps).await?;
            match proxy {
                None => attempt(steps, Step::Tcp, limit, connect(SocketAddr::new(address, HTTPS_PORT))).await?,
                Some((host, port)) => {
                    let through = async {
                        let mut stream = connect_host(host, *port).await?;
                        http_tunnel(&mut stream, &spec.host, None).await?;
                        Ok(stream)
                    };
                    attempt(steps, Step::Tcp, limit, through).await?
                }
            }
        }
        Route::HttpProxy(proxy) | Route::SocksProxy(proxy) => {
            let mut stream = attempt(steps, Step::ProxyConnect, limit, connect_host(&proxy.host, proxy.port)).await?;
            let login = proxy.login.as_ref().map(|(username, password)| (username.as_str(), password.as_str()));
            if matches!(spec.route, Route::HttpProxy(_)) {
                attempt(steps, Step::ProxyTunnel, limit, http_tunnel(&mut stream, &spec.host, login)).await?;
            } else {
                attempt(steps, Step::ProxyTunnel, limit, socks_tunnel(&mut stream, &spec.host, login)).await?;
            }
            stream
        }
    };
    if spec.last <= Step::Tcp {
        return None;
    }
    let ech = match &spec.route {
        Route::Direct { ech, .. } => Some(ech.as_slice()),
        _ => None,
    };
    let mut tls = attempt(steps, Step::Tls, limit, handshake(stream, &spec.host, ech)).await?;
    if let Some(last) = steps.last_mut() {
        last.encrypted = tls.get_ref().1.ech_status() == EchStatus::Accepted;
    }
    if spec.last <= Step::Tls {
        return None;
    }
    let status = attempt(steps, Step::Http, limit, request_home(&mut tls, &spec.host, &spec.headers)).await?;
    if let Some(last) = steps.last_mut() {
        last.status = status;
    }
    None
}

/// 做一步并计时，结果加进 steps；最多等 limit，通了交出这一步拿到的东西
async fn attempt<T>(steps: &mut Vec<Outcome>, step: Step, limit: Duration, work: impl Future<Output = Result<T, Failure>>) -> Option<T> {
    let started = Instant::now();
    let outcome = timeout(limit, work).await.unwrap_or(Err(Failure::Timeout));
    let ms = elapsed_ms(started);
    match outcome {
        Ok(value) => {
            steps.push(Outcome::new(step, Failure::None, ms));
            Some(value)
        }
        Err(failure) => {
            steps.push(Outcome::new(step, failure, ms));
            None
        }
    }
}

/// 问系统 DNS，有 IPv4 地址时用第一个 IPv4 的
async fn resolve(spec: &Spec, steps: &mut Vec<Outcome>) -> Option<IpAddr> {
    let started = Instant::now();
    let found = timeout(spec.limit, lookup_host((spec.host.as_str(), HTTPS_PORT))).await;
    let ms = elapsed_ms(started);
    let addresses: Vec<SocketAddr> = match found {
        Ok(Ok(addresses)) => addresses.collect(),
        Ok(Err(_)) => Vec::new(),
        Err(_) => {
            steps.push(Outcome::new(Step::Dns, Failure::Timeout, ms));
            return None;
        }
    };
    let Some(chosen) = addresses.iter().find(|address| address.is_ipv4()).or(addresses.first()) else {
        steps.push(Outcome::new(Step::Dns, Failure::NotResolved, ms));
        return None;
    };
    let mut outcome = Outcome::new(Step::Dns, Failure::None, ms);
    outcome.address = Some(chosen.ip().to_string());
    steps.push(outcome);
    Some(chosen.ip())
}

async fn connect(address: SocketAddr) -> Result<TcpStream, Failure> {
    let stream = TcpStream::connect(address).await?;
    stream.set_nodelay(true)?;
    Ok(stream)
}

/// 连上 host 的 port 端口：host 是域名时问系统 DNS，挨个地址试，都连不上时报最后一个的原因
async fn connect_host(host: &str, port: u16) -> Result<TcpStream, Failure> {
    let addresses: Vec<SocketAddr> = lookup_host((host, port)).await.map_err(|_| Failure::NotResolved)?.collect();
    let mut failure = Failure::NotResolved;
    for address in addresses {
        match connect(address).await {
            Ok(stream) => return Ok(stream),
            Err(error) => failure = error,
        }
    }
    Err(failure)
}

/// 请 HTTP 代理接到 host 的 443 端口（CONNECT），login 是代理要的用户名和密码
async fn http_tunnel(stream: &mut TcpStream, host: &str, login: Option<(&str, &str)>) -> Result<(), Failure> {
    let mut head = format!("CONNECT {host}:{HTTPS_PORT} HTTP/1.1\r\nHost: {host}:{HTTPS_PORT}\r\n");
    if let Some((username, password)) = login {
        head += &format!("Proxy-Authorization: Basic {}\r\n", BASE64.encode(format!("{username}:{password}")));
    }
    head += "\r\n";
    stream.write_all(head.as_bytes()).await?;
    let reply = read_head(stream).await?;
    match status_of(&reply)? {
        200..=299 => Ok(()),
        407 => Err(Failure::ProxyAuth),
        _ => Err(Failure::ProxyRefused),
    }
}

/// 请 SOCKS5 代理接到 host 的 443 端口，域名交给代理去查；login 是代理要的用户名和密码（RFC 1928、1929）
async fn socks_tunnel(stream: &mut TcpStream, host: &str, login: Option<(&str, &str)>) -> Result<(), Failure> {
    const VERSION: u8 = 5;
    const NO_LOGIN: u8 = 0;
    const PASSWORD: u8 = 2;
    const NO_METHOD: u8 = 0xFF;
    const LOGIN_VERSION: u8 = 1;
    const CONNECT: u8 = 1;
    const DOMAIN: u8 = 3;
    const IPV4: u8 = 1;
    const IPV6: u8 = 4;
    let greeting: &[u8] = if login.is_some() { &[VERSION, 2, NO_LOGIN, PASSWORD] } else { &[VERSION, 1, NO_LOGIN] };
    stream.write_all(greeting).await?;
    let mut chosen = [0u8; 2];
    stream.read_exact(&mut chosen).await?;
    match (chosen[1], login) {
        (NO_LOGIN, _) => {}
        (PASSWORD, Some((username, password))) => {
            let (username, password) = (username.as_bytes(), password.as_bytes());
            if username.len() > 255 || password.len() > 255 {
                return Err(Failure::ProxyAuth);
            }
            let mut message = vec![LOGIN_VERSION, username.len() as u8];
            message.extend_from_slice(username);
            message.push(password.len() as u8);
            message.extend_from_slice(password);
            stream.write_all(&message).await?;
            let mut answer = [0u8; 2];
            stream.read_exact(&mut answer).await?;
            if answer[1] != 0 {
                return Err(Failure::ProxyAuth);
            }
        }
        (NO_METHOD, _) | (PASSWORD, None) => return Err(Failure::ProxyAuth),
        _ => return Err(Failure::ProxyRefused),
    }
    let name = host.as_bytes();
    if name.len() > 255 {
        return Err(Failure::Other);
    }
    let mut request = vec![VERSION, CONNECT, 0, DOMAIN, name.len() as u8];
    request.extend_from_slice(name);
    request.extend_from_slice(&HTTPS_PORT.to_be_bytes());
    stream.write_all(&request).await?;
    let mut reply = [0u8; 4];
    stream.read_exact(&mut reply).await?;
    if reply[1] != 0 {
        return Err(Failure::ProxyRefused);
    }
    // 回复里还有代理那边用的地址和端口，读掉
    let bound = match reply[3] {
        IPV4 => 4,
        IPV6 => 16,
        DOMAIN => stream.read_u8().await? as usize,
        _ => return Err(Failure::ProxyRefused),
    };
    let mut rest = vec![0u8; bound + 2];
    stream.read_exact(&mut rest).await?;
    Ok(())
}

/// 在连好的连接上和 host 握手，ech 不为 None 时用它把域名加密；证书照系统的信任校验，核对是不是 host 的
async fn handshake(stream: TcpStream, host: &str, ech: Option<&[u8]>) -> Result<tokio_rustls::client::TlsStream<TcpStream>, Failure> {
    let config = tls::config(ech, &[b"http/1.1"])?;
    let name = ServerName::try_from(host.to_owned()).map_err(|_| Failure::Other)?;
    Ok(TlsConnector::from(Arc::new(config)).connect(name, stream).await?)
}

/// 请求首页，返回状态码；带上 headers，读到状态那一行就够了
async fn request_home<S: AsyncRead + AsyncWrite + Unpin>(stream: &mut S, host: &str, headers: &[(String, String)]) -> Result<u16, Failure> {
    let mut request = format!("GET / HTTP/1.1\r\nHost: {host}\r\n");
    for (name, value) in headers {
        request += &format!("{name}: {value}\r\n");
    }
    request += "Connection: close\r\n\r\n";
    stream.write_all(request.as_bytes()).await?;
    stream.flush().await?;
    let line = read_line(stream).await?;
    status_of(&line)
}

/// 读到第一个换行，回复太长或者没读到换行就断了时出错
async fn read_line<S: AsyncRead + Unpin>(stream: &mut S) -> Result<Vec<u8>, Failure> {
    read_until(stream, b"\r\n", STATUS_LINE_MAX).await
}

/// 读完回复头（读到空行）
async fn read_head<S: AsyncRead + Unpin>(stream: &mut S) -> Result<Vec<u8>, Failure> {
    read_until(stream, b"\r\n\r\n", HEAD_MAX).await
}

/// 一个字节一个字节地读到 end 为止，只读回复头，不多读后面的内容
async fn read_until<S: AsyncRead + Unpin>(stream: &mut S, end: &[u8], max: usize) -> Result<Vec<u8>, Failure> {
    let mut bytes = Vec::new();
    while !bytes.ends_with(end) {
        if bytes.len() >= max {
            return Err(Failure::Other);
        }
        bytes.push(stream.read_u8().await?);
    }
    Ok(bytes)
}

/// HTTP 回复第一行里的状态码
fn status_of(head: &[u8]) -> Result<u16, Failure> {
    let text = String::from_utf8_lossy(head);
    let mut parts = text.split_whitespace();
    match (parts.next(), parts.next().and_then(|code| code.parse().ok())) {
        (Some(version), Some(code)) if version.starts_with("HTTP/") => Ok(code),
        _ => Err(Failure::Other),
    }
}

fn elapsed_ms(started: Instant) -> u32 {
    u32::try_from(started.elapsed().as_millis()).unwrap_or(u32::MAX)
}
