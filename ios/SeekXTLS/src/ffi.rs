//! 给 Swift 用的 C 接口，声明在 `include/seekx_tls.h`。传进来的东西在函数返回前都复制好，回调时给的指针只在回调期间有效

use std::ffi::{CStr, CString, c_char, c_void};
use std::net::IpAddr;
use std::ptr;
use std::sync::Arc;
use std::time::Duration;

use reqwest::header::{HeaderMap, HeaderName, HeaderValue};
use reqwest::{Method, Url};

use crate::client::{Client, Request, Response};
use crate::failure::{self, Failure};
use crate::probe::{self, Outcome, Route, Spec, Step};
use crate::proxy::AppProxy;
use crate::tasks;

#[repr(C)]
pub struct SeekxHeader {
    name: *const c_char,
    value: *const c_char,
}

#[repr(C)]
pub struct SeekxRequest {
    method: *const c_char,
    url: *const c_char,
    headers: *const SeekxHeader,
    header_count: usize,
    body: *const u8,
    body_length: usize,
}

#[repr(C)]
pub struct SeekxResponse {
    status: u16,
    headers: *const SeekxHeader,
    header_count: usize,
    body: *const u8,
    body_length: usize,
}

#[repr(C)]
pub struct SeekxProbe {
    host: *const c_char,
    route: u32,
    address: *const c_char,
    port: u16,
    username: *const c_char,
    password: *const c_char,
    ech: *const u8,
    ech_length: usize,
    headers: *const SeekxHeader,
    header_count: usize,
    last: u32,
    timeout_ms: u32,
}

#[repr(C)]
pub struct SeekxStepResult {
    step: Step,
    failure: Failure,
    ms: u32,
    status: u16,
    encrypted: bool,
    address: *const c_char,
}

pub type SeekxResponded = extern "C" fn(context: *mut c_void, response: *const SeekxResponse, failure: Failure, detail: *const c_char);
pub type SeekxProbed = extern "C" fn(context: *mut c_void, steps: *const SeekxStepResult, count: usize);

/// 发请求的客户端（直连或经 App 代理），交给 Swift 的是它的指针
pub struct SeekxClient(Arc<Client>);

/// 调用的地方给的上下文，原样交回给回调
struct Context(*mut c_void);

// 上下文只是交回给回调的一个数，这里不碰它指向的东西
unsafe impl Send for Context {}

/// # Safety
/// node 是 C 字符串，ech 指向 ech_length 个字节，failure 可写
#[unsafe(no_mangle)]
pub unsafe extern "C" fn seekx_client_new(node: *const c_char, ech: *const u8, ech_length: usize, timeout_ms: u32, failure: *mut Failure) -> *mut SeekxClient {
    let made = (|| {
        let node: IpAddr = unsafe { text(node) }.and_then(|node| node.parse().ok()).ok_or(Failure::Other)?;
        let ech = unsafe { bytes(ech, ech_length) };
        let _entered = tasks::runtime().ok_or(Failure::Other)?.enter();
        Client::new(node, ech, Duration::from_millis(timeout_ms.into()))
    })();
    unsafe { hand_over(made, failure) }
}

/// # Safety
/// address、username、password 是 C 字符串（username、password 可以为 NULL），failure 可写
#[unsafe(no_mangle)]
pub unsafe extern "C" fn seekx_client_new_proxy(
    route: u32,
    address: *const c_char,
    port: u16,
    username: *const c_char,
    password: *const c_char,
    timeout_ms: u32,
    failure: *mut Failure,
) -> *mut SeekxClient {
    let made = (|| {
        let proxy = unsafe { read_proxy(route, address, port, username, password) }.ok_or(Failure::Other)?;
        let _entered = tasks::runtime().ok_or(Failure::Other)?.enter();
        Client::through(&proxy, Duration::from_millis(timeout_ms.into()))
    })();
    unsafe { hand_over(made, failure) }
}

/// 建好的客户端交给 Swift；没建成时返回 NULL，原因写进 failure
unsafe fn hand_over(made: Result<Client, Failure>, failure: *mut Failure) -> *mut SeekxClient {
    match made {
        Ok(client) => Box::into_raw(Box::new(SeekxClient(Arc::new(client)))),
        Err(reason) => {
            if !failure.is_null() {
                unsafe { failure.write(reason) };
            }
            ptr::null_mut()
        }
    }
}

/// # Safety
/// client 是 seekx_client_new 给的、还没交回来过的指针，或者为 NULL
#[unsafe(no_mangle)]
pub unsafe extern "C" fn seekx_client_free(client: *mut SeekxClient) {
    if !client.is_null() {
        drop(unsafe { Box::from_raw(client) });
    }
}

/// # Safety
/// client 是还在用的客户端，request 里的指针都有效
#[unsafe(no_mangle)]
pub unsafe extern "C" fn seekx_send(client: *const SeekxClient, request: *const SeekxRequest, context: *mut c_void, done: SeekxResponded) -> u64 {
    let context = Context(context);
    let deliver = move |outcome: Result<Result<Response, reqwest::Error>, Failure>| {
        let context = context;
        match outcome {
            Ok(Ok(response)) => respond(context, done, &response),
            Ok(Err(error)) => fail(context, done, Failure::of(&error), Some(failure::detail(&error))),
            Err(reason) => fail(context, done, reason, None),
        }
    };
    let Some(client) = (unsafe { client.as_ref() }) else {
        deliver(Err(Failure::Other));
        return 0;
    };
    let request = match unsafe { request.as_ref() }.map(|request| unsafe { read_request(request) }) {
        Some(Ok(request)) => request,
        _ => {
            deliver(Err(Failure::Other));
            return 0;
        }
    };
    let client = client.0.clone();
    tasks::spawn(async move { client.send(request).await }, deliver)
}

#[unsafe(no_mangle)]
pub extern "C" fn seekx_cancel(task: u64) {
    tasks::cancel(task);
}

/// # Safety
/// probe 里的指针都有效
#[unsafe(no_mangle)]
pub unsafe extern "C" fn seekx_probe(probe: *const SeekxProbe, context: *mut c_void, done: SeekxProbed) -> u64 {
    let context = Context(context);
    let deliver = move |outcome: Result<Vec<Outcome>, Failure>| {
        let context = context;
        report(context, done, &outcome.unwrap_or_default());
    };
    match unsafe { probe.as_ref() }.and_then(|probe| unsafe { read_probe(probe) }) {
        Some(spec) => tasks::spawn(probe::run(spec), deliver),
        None => {
            deliver(Err(Failure::Other));
            0
        }
    }
}

unsafe fn read_request(request: &SeekxRequest) -> Result<Request, Failure> {
    let method = unsafe { text(request.method) }.and_then(|method| Method::from_bytes(method.as_bytes()).ok()).ok_or(Failure::Other)?;
    let url = unsafe { text(request.url) }.and_then(|url| Url::parse(&url).ok()).ok_or(Failure::Other)?;
    let mut headers = HeaderMap::new();
    for (name, value) in unsafe { header_list(request.headers, request.header_count) } {
        let name = HeaderName::from_bytes(name.as_bytes()).map_err(|_| Failure::Other)?;
        let value = HeaderValue::from_bytes(value.as_bytes()).map_err(|_| Failure::Other)?;
        headers.append(name, value);
    }
    let body = unsafe { bytes(request.body, request.body_length) }.to_vec();
    Ok(Request { method, url, headers, body })
}

/// App 代理：route 是 `SeekxRoute` 里经 HTTP 代理（2）或 SOCKS5 代理（3）的那两种，别的不收
unsafe fn read_proxy(route: u32, address: *const c_char, port: u16, username: *const c_char, password: *const c_char) -> Option<AppProxy> {
    let socks = match route {
        2 => false,
        3 => true,
        _ => return None,
    };
    let host = unsafe { text(address) }?;
    let login = unsafe { text(username) }.map(|username| (username, unsafe { text(password) }.unwrap_or_default()));
    Some(AppProxy { socks, host, port, login })
}

unsafe fn read_probe(probe: &SeekxProbe) -> Option<Spec> {
    let host = unsafe { text(probe.host) }?;
    let address = unsafe { text(probe.address) };
    let route = match probe.route {
        0 => Route::Direct { node: address?.parse().ok()?, ech: unsafe { bytes(probe.ech, probe.ech_length) }.to_vec() },
        1 => Route::System { proxy: address.map(|host| (host, probe.port)) },
        _ => Route::AppProxy(unsafe { read_proxy(probe.route, probe.address, probe.port, probe.username, probe.password) }?),
    };
    let last = match probe.last {
        0 => Step::Dns,
        1 => Step::ProxyConnect,
        2 => Step::ProxyTunnel,
        3 => Step::Tcp,
        4 => Step::Tls,
        5 => Step::Http,
        _ => return None,
    };
    // 请求首页的头由这里拼进请求，带换行的值会把请求拆开，不收
    let headers = unsafe { header_list(probe.headers, probe.header_count) };
    if headers.iter().any(|(name, value)| [name, value].iter().any(|part| part.contains(['\r', '\n']))) {
        return None;
    }
    Some(Spec { host, route, headers, last, limit: Duration::from_millis(probe.timeout_ms.into()) })
}

/// 把回复交给回调：头和正文的指针在回调期间有效
fn respond(context: Context, done: SeekxResponded, response: &Response) {
    // 头的值里不会有 NUL（HTTP 不允许），真有时那个头不交
    let owned: Vec<(CString, CString)> = response
        .headers
        .iter()
        .filter_map(|(name, value)| Some((CString::new(name.as_str()).ok()?, CString::new(value.as_str()).ok()?)))
        .collect();
    let headers: Vec<SeekxHeader> = owned.iter().map(|(name, value)| SeekxHeader { name: name.as_ptr(), value: value.as_ptr() }).collect();
    let reply = SeekxResponse {
        status: response.status,
        headers: headers.as_ptr(),
        header_count: headers.len(),
        body: response.body.as_ptr(),
        body_length: response.body.len(),
    };
    done(context.0, &reply, Failure::None, ptr::null());
}

fn fail(context: Context, done: SeekxResponded, reason: Failure, detail: Option<String>) {
    let detail = detail.and_then(|detail| CString::new(detail).ok());
    done(context.0, ptr::null(), reason, detail.as_ref().map_or(ptr::null(), |detail| detail.as_ptr()));
}

/// 把测出来的每一步交给回调：地址的指针在回调期间有效
fn report(context: Context, done: SeekxProbed, steps: &[Outcome]) {
    let addresses: Vec<Option<CString>> = steps.iter().map(|step| step.address.as_deref().and_then(|address| CString::new(address).ok())).collect();
    let results: Vec<SeekxStepResult> = steps
        .iter()
        .zip(&addresses)
        .map(|(step, address)| SeekxStepResult {
            step: step.step,
            failure: step.failure,
            ms: step.ms,
            status: step.status,
            encrypted: step.encrypted,
            address: address.as_ref().map_or(ptr::null(), |address| address.as_ptr()),
        })
        .collect();
    done(context.0, results.as_ptr(), results.len());
}

/// C 字符串转成 Rust 的，NULL 或者不是 UTF-8 时为 None
unsafe fn text(pointer: *const c_char) -> Option<String> {
    if pointer.is_null() {
        return None;
    }
    unsafe { CStr::from_ptr(pointer) }.to_str().ok().map(str::to_owned)
}

unsafe fn bytes<'a>(pointer: *const u8, length: usize) -> &'a [u8] {
    if pointer.is_null() || length == 0 {
        return &[];
    }
    unsafe { std::slice::from_raw_parts(pointer, length) }
}

unsafe fn header_list(pointer: *const SeekxHeader, count: usize) -> Vec<(String, String)> {
    if pointer.is_null() {
        return Vec::new();
    }
    unsafe { std::slice::from_raw_parts(pointer, count) }
        .iter()
        .filter_map(|header| Some((unsafe { text(header.name) }?, unsafe { text(header.value) }?)))
        .collect()
}
