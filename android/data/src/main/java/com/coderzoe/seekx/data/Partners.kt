package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.FriendsPage
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ProvidersPage

/** 站点的合作商家和友站链接，照网页那两页取 */
class Partners internal constructor(private val site: SiteClient) {
    suspend fun providers(): ProvidersPage = site.read(NodeSeek.PROVIDERS_PAGE, parse = NodeSeek::parseProviders)

    suspend fun friends(): FriendsPage = site.read(NodeSeek.FRIENDS_PAGE, parse = NodeSeek::parseFriends)
}
