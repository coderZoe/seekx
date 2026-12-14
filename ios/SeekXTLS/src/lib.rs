//! SeekX 免代理直连用的 HTTPS：连给定的 Cloudflare 节点，握手用 ECH 把域名加密，证书照苹果系统的信任校验；
//! 另外一步步测连接，给网络配置页用。给 Swift 用的 C 接口在 `include/seekx_tls.h`，由 `ffi` 实现

mod client;
mod failure;
mod ffi;
mod probe;
mod proxy;
mod tasks;
mod tls;
