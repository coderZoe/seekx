package com.coderzoe.seekx.core

/** 站点的访问细节（地址、请求、响应的解析和页面脚本），只给核心层和数据层用，界面模块用到标了它的东西时编译不过 */
@RequiresOptIn(message = "站点的地址、请求、解析和页面脚本只给数据层用，界面从数据层拿", level = RequiresOptIn.Level.ERROR)
@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION, AnnotationTarget.PROPERTY)
annotation class SiteAccess
