//! 没成的原因：按出错的经过分成 Swift 那边认得的几种

use std::error::Error;
use std::io;

/// 没成的原因，和 `seekx_tls.h` 的 `SeekxFailure` 一一对应
#[repr(u32)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Failure {
    None = 0,
    Cancelled,
    Timeout,
    Refused,
    Reset,
    Unreachable,
    Closed,
    NotResolved,
    Certificate,
    EchRejected,
    EchUnusable,
    ProxyRefused,
    ProxyAuth,
    NotConnected,
    Other,
}

impl Failure {
    /// 从外到里找第一个认得出的原因，都认不出时算其他
    pub fn of(error: &(dyn Error + 'static)) -> Failure {
        let mut current = Some(error);
        while let Some(error) = current {
            if let Some(failure) = known(error) {
                return failure;
            }
            current = error.source();
        }
        Failure::Other
    }
}

impl From<io::Error> for Failure {
    fn from(error: io::Error) -> Failure {
        Failure::of(&error)
    }
}

/// 一个请求没成：原因，和给日志看的出错经过
pub struct Trouble {
    pub failure: Failure,
    pub detail: Option<String>,
}

impl From<Failure> for Trouble {
    fn from(failure: Failure) -> Trouble {
        Trouble { failure, detail: None }
    }
}

impl From<reqwest::Error> for Trouble {
    fn from(error: reqwest::Error) -> Trouble {
        let error = error.without_url();
        let failure = match Failure::of(&error) {
            // 这几种只说得出怎么断的，还没连上时请求肯定没发出去，要分开
            Failure::Timeout | Failure::Reset | Failure::Closed | Failure::Other if error.is_connect() => Failure::NotConnected,
            failure => failure,
        };
        Trouble { failure, detail: Some(detail(&error)) }
    }
}

fn known(error: &(dyn Error + 'static)) -> Option<Failure> {
    if let Some(tls) = error.downcast_ref::<rustls::Error>() {
        return Some(of_tls(tls));
    }
    if let Some(io) = error.downcast_ref::<io::Error>() {
        // 包着别的错误的 io::Error（比如握手出的错）：source() 会跳过被包的那个，要自己拿出来看
        if let Some(failure) = io.get_ref().and_then(|inner| known(inner)) {
            return Some(failure);
        }
        return of_io(io.kind());
    }
    if error.is::<tokio::time::error::Elapsed>() {
        return Some(Failure::Timeout);
    }
    if let Some(http) = error.downcast_ref::<reqwest::Error>() {
        if http.is_timeout() {
            return Some(Failure::Timeout);
        }
    }
    if let Some(http) = error.downcast_ref::<hyper::Error>() {
        if http.is_incomplete_message() || http.is_canceled() {
            return Some(Failure::Closed);
        }
    }
    None
}

fn of_tls(error: &rustls::Error) -> Failure {
    match error {
        rustls::Error::InvalidCertificate(_) => Failure::Certificate,
        rustls::Error::PeerIncompatible(rustls::PeerIncompatible::ServerRejectedEncryptedClientHello(_)) => Failure::EchRejected,
        rustls::Error::InvalidEncryptedClientHello(_) => Failure::EchUnusable,
        _ => Failure::Other,
    }
}

fn of_io(kind: io::ErrorKind) -> Option<Failure> {
    use io::ErrorKind::*;
    Some(match kind {
        TimedOut => Failure::Timeout,
        ConnectionRefused => Failure::Refused,
        ConnectionReset | ConnectionAborted | BrokenPipe => Failure::Reset,
        HostUnreachable | NetworkUnreachable | NetworkDown => Failure::Unreachable,
        UnexpectedEof | NotConnected => Failure::Closed,
        _ => return None,
    })
}

/// 出错的经过，从外到里用冒号连起来
fn detail(error: &(dyn Error + 'static)) -> String {
    let mut parts = vec![error.to_string()];
    let mut current = error.source();
    while let Some(error) = current {
        let text = error.to_string();
        if parts.last() != Some(&text) {
            parts.push(text);
        }
        current = error.source();
    }
    parts.join(": ")
}
