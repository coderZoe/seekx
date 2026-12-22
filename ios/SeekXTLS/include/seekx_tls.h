#ifndef SEEKX_TLS_H
#define SEEKX_TLS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* 原生请求用的 HTTPS：免代理直连时连给定的 Cloudflare 节点，握手用 ECH 把域名加密；系统没有能用的代理接口时经 App 代理连。
   证书都照系统的信任校验。另外一步步测连接（网络配置页用）。回调都在后台线程上调，传进去的指针只在调用期间有效 */

/** 一个请求头或回复头 */
typedef struct {
    const char *name;
    const char *value;
} SeekxHeader;

/** 没成的原因 */
typedef enum __attribute__((enum_extensibility(closed))) SeekxFailure : uint32_t {
    SeekxFailureNone,
    /** 被 seekx_cancel 取消了 */
    SeekxFailureCancelled,
    /** 等了限定的时间没有回应 */
    SeekxFailureTimeout,
    SeekxFailureRefused,
    SeekxFailureReset,
    SeekxFailureUnreachable,
    /** 对方没说原因就关了连接 */
    SeekxFailureClosed,
    /** 系统 DNS 查不到这个域名 */
    SeekxFailureNotResolved,
    /** 证书不可信，或者不是这个域名的 */
    SeekxFailureCertificate,
    /** 站点不收这份 ECH 公钥（公钥换了），握手停在发出请求之前 */
    SeekxFailureEchRejected,
    /** 给的 ECH 公钥读不出来，或者没有能用的加密方式 */
    SeekxFailureEchUnusable,
    /** 代理不肯接到站点 */
    SeekxFailureProxyRefused,
    /** 代理说用户名或密码不对，或者它要用户名密码而没给 */
    SeekxFailureProxyAuth,
    /** 发请求时没连上：连接或握手途中超时、断开，或者代理没接通，请求没有发出去 */
    SeekxFailureNotConnected,
    SeekxFailureOther,
} SeekxFailure;

/* ---------- 发请求 ---------- */

typedef struct {
    const char *method;
    const char *url;
    const SeekxHeader *headers;
    size_t header_count;
    const uint8_t *body;
    size_t body_length;
} SeekxRequest;

/** 站点的回复：正文已经照 Content-Encoding 解压，同名的头分开给 */
typedef struct {
    uint16_t status;
    const SeekxHeader *headers;
    size_t header_count;
    const uint8_t *body;
    size_t body_length;
} SeekxResponse;

/** 请求做完时调一次：成功时 failure 是 SeekxFailureNone，否则 response 为 NULL；detail 是给日志看的出错经过，没有时为 NULL */
typedef void (*SeekxResponded)(void *context, const SeekxResponse *response, SeekxFailure failure, const char *detail);

typedef struct SeekxClient SeekxClient;

/**
 * 新建直连客户端：所有请求都连 node（IP 地址）的 443 端口，握手用 ech（DNS 里 HTTPS 记录的 ech 参数）把域名加密，
 * 证书照系统的信任校验；只发 https 的请求，不跟着跳转、不存 Cookie，连接、发正文、收回复时没有动静最多等 timeout_ms 毫秒。
 * node 不是 IP 地址、ech 用不了时返回 NULL，原因写进 failure
 */
SeekxClient *seekx_client_new(const char *node, const uint8_t *ech, size_t ech_length, uint32_t timeout_ms, SeekxFailure *failure);

/**
 * 新建经 App 代理的客户端：route 是 SeekxRouteHttpProxy 或 SeekxRouteSocksProxy，address、port 是代理，username、password 没有时为 NULL；
 * 域名交给代理（SOCKS5 也由代理去查），握手照常，证书照系统的信任校验；只发 https 的请求，不跟着跳转、不存 Cookie，连接、发正文、收回复时没有动静最多等 timeout_ms 毫秒。
 * route 不对、代理地址用不了时返回 NULL，原因写进 failure
 */
SeekxClient *seekx_client_new_proxy(uint32_t route, const char *address, uint16_t port, const char *username, const char *password, uint32_t timeout_ms, SeekxFailure *failure);
/** 不再用这个客户端；还没做完的请求照常做完 */
void seekx_client_free(SeekxClient *client);

/** 发一个请求，马上返回它的编号（交给 seekx_cancel），做完时调 done */
uint64_t seekx_send(const SeekxClient *client, const SeekxRequest *request, void *context, SeekxResponded done);

/** 取消一个请求或一次测试：还没做完时停下，照样调一次 done；已经做完时什么也不做 */
void seekx_cancel(uint64_t task);

/* ---------- 一步步测连接 ---------- */

/** 连一个域名的几步 */
typedef enum __attribute__((enum_extensibility(closed))) SeekxStep : uint32_t {
    /** 问系统 DNS */
    SeekxStepDns,
    /** 连上 App 代理 */
    SeekxStepProxyConnect,
    /** 请 App 代理接到站点 */
    SeekxStepProxyTunnel,
    /** 连上站点（照系统网络时，系统设了 HTTP 代理就是连上它、请它接到站点） */
    SeekxStepTcp,
    SeekxStepTls,
    /** 请求首页 */
    SeekxStepHttp,
} SeekxStep;

/** 测连接时怎么连 */
typedef enum __attribute__((enum_extensibility(closed))) SeekxRoute : uint32_t {
    /** 直连：连 address（Cloudflare 节点）的 443 端口，握手用 ech 把域名加密 */
    SeekxRouteDirect,
    /** 照系统网络：问系统 DNS；address 不为 NULL 时经这个 HTTP 代理（系统设的）连 */
    SeekxRouteSystem,
    /** 经 App 代理（HTTP），可带用户名密码 */
    SeekxRouteHttpProxy,
    /** 经 App 代理（SOCKS5），可带用户名密码，域名交给代理去查 */
    SeekxRouteSocksProxy,
} SeekxRoute;

typedef struct {
    /** 要测的域名 */
    const char *host;
    SeekxRoute route;
    /** 直连时是节点地址，经代理时是代理的地址，照系统网络时是系统设的 HTTP 代理（没有时为 NULL） */
    const char *address;
    /** 代理的端口 */
    uint16_t port;
    /** 代理的用户名、密码，没有时为 NULL */
    const char *username;
    const char *password;
    /** 直连握手用的 ECH 公钥，只测连接时可以为空 */
    const uint8_t *ech;
    size_t ech_length;
    /** 请求首页时带的头（Host 和 Connection 由这里加） */
    const SeekxHeader *headers;
    size_t header_count;
    /** 测到这一步为止 */
    SeekxStep last;
    /** 每一步最多等多少毫秒 */
    uint32_t timeout_ms;
} SeekxProbe;

/** 一步的结果 */
typedef struct {
    SeekxStep step;
    SeekxFailure failure;
    /** 这一步用了多少毫秒 */
    uint32_t ms;
    /** 请求首页时站点回的状态码 */
    uint16_t status;
    /** 握手时域名用 ECH 加密了（站点收了公钥） */
    bool encrypted;
    /** 问 DNS 时系统给的地址 */
    const char *address;
} SeekxStepResult;

/** 测完时调一次：走到的每一步，没通的那步之后不再测；被取消时 count 为 0 */
typedef void (*SeekxProbed)(void *context, const SeekxStepResult *steps, size_t count);

/** 照 probe 一步步测，马上返回编号（交给 seekx_cancel），测完时调 done */
uint64_t seekx_probe(const SeekxProbe *probe, void *context, SeekxProbed done);

#endif
