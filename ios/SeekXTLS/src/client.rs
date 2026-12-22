//! 原生请求：免代理直连，或者经 App 代理

use std::convert::Infallible;
use std::net::{IpAddr, SocketAddr};
use std::pin::{Pin, pin};
use std::sync::Arc;
use std::task::{Context, Poll};
use std::time::Duration;

use bytes::{Bytes, BytesMut};
use http_body::{Body, Frame, SizeHint};
use reqwest::dns::{Addrs, Name, Resolve, Resolving};
use reqwest::header::HeaderMap;
use reqwest::{ClientBuilder, Method, Url};
use rustls::ClientConfig;
use tokio::sync::Notify;
use tokio::time::{sleep, timeout};

use crate::failure::{Failure, Trouble};
use crate::proxy::AppProxy;
use crate::tls;

/// 正文分多大一块交出去，是 HTTP/2 一帧默认的上限
const UPLOAD_CHUNK: usize = 16 * 1024;

/// 发请求的客户端：直连时所有请求都连同一个节点的 443 端口，握手用同一份 ECH 公钥把域名加密；经 App 代理时域名交给代理，握手照常。
/// HTTP/2 和 HTTP/1.1 由站点挑，连接按域名留着接着用。只发 https 的请求；不跟着跳转、不存 Cookie，这些由 app 自己管
pub struct Client {
    http: reqwest::Client,
    /// 最多等多久没有动静：连接、发出下一块正文、收到下一段回复
    quiet: Duration,
}

pub struct Request {
    pub method: Method,
    pub url: Url,
    pub headers: HeaderMap,
    pub body: Vec<u8>,
}

/// 站点的回复：正文照 Content-Encoding 解压好了，同名的头分开放
pub struct Response {
    pub status: u16,
    pub headers: Vec<(String, String)>,
    pub body: Bytes,
}

impl Client {
    /// 连 node 的客户端，握手用 ech 加密域名；最多等 quiet 没有动静。要在运行时里建
    pub fn new(node: IpAddr, ech: &[u8], quiet: Duration) -> Result<Client, Failure> {
        let tls = tls::config(Some(ech), &[b"h2", b"http/1.1"])?;
        Client::build(settings(tls, quiet).dns_resolver(Arc::new(Node(node))), quiet)
    }

    /// 经 App 代理 proxy 的客户端，证书照系统的信任校验；最多等 quiet 没有动静。要在运行时里建
    pub fn through(proxy: &AppProxy, quiet: Duration) -> Result<Client, Failure> {
        let tls = tls::config(None, &[b"h2", b"http/1.1"])?;
        Client::build(settings(tls, quiet).proxy(proxy.reqwest().ok_or(Failure::Other)?), quiet)
    }

    fn build(settings: ClientBuilder, quiet: Duration) -> Result<Client, Failure> {
        let http = settings.build().map_err(|_| Failure::Other)?;
        Ok(Client { http, quiet })
    }

    pub async fn send(&self, request: Request) -> Result<Response, Trouble> {
        let moved = Arc::new(Notify::new());
        let mut builder = self.http.request(request.method, request.url).headers(request.headers);
        // 没有正文时不带，免得多出一个 Content-Length: 0，和浏览器发的不一样
        if !request.body.is_empty() {
            builder = builder.body(reqwest::Body::wrap(Upload { rest: request.body.into(), moved: moved.clone() }));
        }
        let mut replying = pin!(builder.send());
        let mut response = loop {
            tokio::select! {
                // 连接的时限和 quiet 一样长，先看它，没连上时才说得出是没连上
                biased;
                reply = &mut replying => break reply?,
                () = moved.notified() => {}
                () = async { sleep(self.quiet).await } => return Err(Failure::Timeout.into()),
            }
        };
        let status = response.status().as_u16();
        let headers = response
            .headers()
            .iter()
            .map(|(name, value)| (name.as_str().to_owned(), String::from_utf8_lossy(value.as_bytes()).into_owned()))
            .collect();
        let mut body = BytesMut::new();
        while let Some(part) = timeout(self.quiet, response.chunk()).await.map_err(|_| Failure::Timeout)?? {
            body.extend_from_slice(&part);
        }
        Ok(Response { status, headers, body: body.freeze() })
    }
}

/// 直连和经代理都一样的设置。连接断了（换了网络、闲久了被路由器忘掉）没有人来说：等回复时 quiet 过了四分之一还没收到东西就问对方在不在
/// （HTTP/2 的 PING），到 quiet 还没有回应就关掉这条连接，之后的请求建新的
fn settings(tls: ClientConfig, quiet: Duration) -> ClientBuilder {
    let ask = quiet / 4;
    reqwest::Client::builder()
        .tls_backend_preconfigured(tls)
        .https_only(true)
        .redirect(reqwest::redirect::Policy::none())
        .no_proxy()
        .connect_timeout(quiet)
        .http2_keep_alive_interval(ask)
        .http2_keep_alive_timeout(quiet - ask)
}

/// 要发的正文：连接发得动时一块块交出去，每交一块告诉 moved，发得慢和发不动才分得清。只能交一遍，断了不会自动再发
struct Upload {
    rest: Bytes,
    moved: Arc<Notify>,
}

impl Body for Upload {
    type Data = Bytes;
    type Error = Infallible;

    fn poll_frame(mut self: Pin<&mut Self>, _context: &mut Context<'_>) -> Poll<Option<Result<Frame<Bytes>, Infallible>>> {
        if self.rest.is_empty() {
            return Poll::Ready(None);
        }
        self.moved.notify_one();
        let size = self.rest.len().min(UPLOAD_CHUNK);
        Poll::Ready(Some(Ok(Frame::data(self.rest.split_to(size)))))
    }

    fn is_end_stream(&self) -> bool {
        self.rest.is_empty()
    }

    fn size_hint(&self) -> SizeHint {
        SizeHint::with_exact(self.rest.len() as u64)
    }
}

/// 不管问哪个域名都给节点的地址：只有要直连的站点会交给这个客户端
struct Node(IpAddr);

impl Resolve for Node {
    fn resolve(&self, _name: Name) -> Resolving {
        let address = SocketAddr::new(self.0, 0);
        Box::pin(std::future::ready(Ok(Box::new(std::iter::once(address)) as Addrs)))
    }
}
