//! 握手的配置

use std::sync::Arc;

use rustls::ClientConfig;
use rustls::client::{EchConfig, EchMode};
use rustls::crypto::aws_lc_rs;
use rustls::pki_types::EchConfigListBytes;
use rustls_platform_verifier::BuilderVerifierExt;

use crate::failure::Failure;

/// ech 不为 None 时用它把域名加密（ECH 只能用 TLS 1.3），读不出来或者没有能用的加密方式时是 `EchUnusable`；为 None 时照常握手。
/// 证书都照苹果系统的信任校验（系统的根证书和用户装的证书、吊销信息），alpn 是愿意说的 HTTP 版本
pub fn config(ech: Option<&[u8]>, alpn: &[&[u8]]) -> Result<ClientConfig, Failure> {
    let builder = ClientConfig::builder_with_provider(Arc::new(aws_lc_rs::default_provider()));
    let builder = match ech {
        Some(list) => {
            let ech = EchConfig::new(EchConfigListBytes::from(list.to_vec()), aws_lc_rs::hpke::ALL_SUPPORTED_SUITES).map_err(|_| Failure::EchUnusable)?;
            builder.with_ech(EchMode::from(ech)).map_err(|_| Failure::EchUnusable)?
        }
        None => builder.with_safe_default_protocol_versions().map_err(|_| Failure::Other)?,
    };
    let mut config = builder.with_platform_verifier().map_err(|_| Failure::Other)?.with_no_client_auth();
    config.alpn_protocols = alpn.iter().map(|protocol| protocol.to_vec()).collect();
    Ok(config)
}
