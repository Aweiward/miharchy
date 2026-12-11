package eu.kanade.tachiyomi.extension.all.komga

import miharchy.core.ServerSource

/** Stands for Keiyoushi's Komga source: the enhanced tracker accepts it by this class name. Its login is an API key header. */
class Komga(baseUrl: String, name: String = "Komga", private val key: String = "komga-secret") : ServerSource(baseUrl, name) {
    override fun headersBuilder() = super.headersBuilder().add("X-API-Key", key)
}
