//! 原生请求：免代理直连，或者经 App 代理

use std::net::{IpAddr, SocketAddr};
use std::sync::Arc;
use std::time::Duration;

use bytes::Bytes;
use reqwest::dns::{Addrs, Name, Resolve, Resolving};
use reqwest::header::HeaderMap;
use reqwest::{Method, Url};

use crate::failure::Failure;
use crate::proxy::AppProxy;
use crate::tls;

/// 发请求的客户端：直连时所有请求都连同一个节点的 443 端口，握手用同一份 ECH 公钥把域名加密；经 App 代理时域名交给代理，握手照常。
/// HTTP/2 和 HTTP/1.1 由站点挑，连接按域名留着接着用。不跟着跳转、不存 Cookie，这些由 app 自己管
pub struct Client {
    http: reqwest::Client,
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
    /// 连 node 的客户端，握手用 ech 加密域名；连接和每段回复之间最多等 timeout。要在运行时里建
    pub fn new(node: IpAddr, ech: &[u8], timeout: Duration) -> Result<Client, Failure> {
        let tls = tls::config(Some(ech), &[b"h2", b"http/1.1"])?;
        let http = reqwest::Client::builder()
            .tls_backend_preconfigured(tls)
            .dns_resolver(Arc::new(Node(node)))
            .redirect(reqwest::redirect::Policy::none())
            .no_proxy()
            .connect_timeout(timeout)
            .read_timeout(timeout)
            .build()
            .map_err(|_| Failure::Other)?;
        Ok(Client { http })
    }

    /// 经 App 代理 proxy 的客户端，证书照系统的信任校验；连接和每段回复之间最多等 timeout。要在运行时里建
    pub fn through(proxy: &AppProxy, timeout: Duration) -> Result<Client, Failure> {
        let tls = tls::config(None, &[b"h2", b"http/1.1"])?;
        let http = reqwest::Client::builder()
            .tls_backend_preconfigured(tls)
            .proxy(proxy.reqwest().ok_or(Failure::Other)?)
            .redirect(reqwest::redirect::Policy::none())
            .connect_timeout(timeout)
            .read_timeout(timeout)
            .build()
            .map_err(|_| Failure::Other)?;
        Ok(Client { http })
    }

    pub async fn send(&self, request: Request) -> Result<Response, reqwest::Error> {
        let mut builder = self.http.request(request.method, request.url).headers(request.headers);
        // 没有正文时不带，免得多出一个 Content-Length: 0，和浏览器发的不一样
        if !request.body.is_empty() {
            builder = builder.body(request.body);
        }
        let response = builder.send().await.map_err(reqwest::Error::without_url)?;
        let status = response.status().as_u16();
        let headers = response
            .headers()
            .iter()
            .map(|(name, value)| (name.as_str().to_owned(), String::from_utf8_lossy(value.as_bytes()).into_owned()))
            .collect();
        let body = response.bytes().await.map_err(reqwest::Error::without_url)?;
        Ok(Response { status, headers, body })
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
