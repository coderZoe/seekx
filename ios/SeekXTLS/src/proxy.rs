//! App 代理：只给这个 app 用的 HTTP 或 SOCKS5 代理，测连接和经代理发请求都用它

/// App 代理：socks 为 true 时是 SOCKS5（域名交给代理去查），否则是 HTTP 代理（CONNECT）；要登录时带用户名和密码
pub struct AppProxy {
    pub socks: bool,
    pub host: String,
    pub port: u16,
    pub login: Option<(String, String)>,
}

impl AppProxy {
    /// 交给 reqwest 的代理：地址是 IPv6 时加方括号，用户名密码由 reqwest 转义后带上（HTTP 代理放进 Proxy-Authorization，SOCKS5 用它登录）
    pub fn reqwest(&self) -> Option<reqwest::Proxy> {
        let scheme = if self.socks { "socks5h" } else { "http" };
        let host = if self.host.contains(':') { format!("[{}]", self.host) } else { self.host.clone() };
        let proxy = reqwest::Proxy::all(format!("{scheme}://{host}:{}", self.port)).ok()?;
        Some(match &self.login {
            Some((username, password)) => proxy.basic_auth(username, password),
            None => proxy,
        })
    }
}
