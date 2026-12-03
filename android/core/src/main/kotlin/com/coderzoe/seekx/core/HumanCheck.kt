package com.coderzoe.seekx.core

/** 站点表单里的 Cloudflare 验证框（Turnstile）：登录、发邮箱验证码要带它给的令牌。登录页和设置页都只传 sitekey，别的照默认 */
internal object HumanCheck {
    /** 站点的 sitekey，只在 nodeseek.com 的页面上能用 */
    const val SITE_KEY = "0x4AAAAAAAaNy7leGjewpVyR"

    /** 站点加载验证框的脚本，由页面自己决定什么时候画框 */
    const val SCRIPT = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit"
}
