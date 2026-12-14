// Copied from mihonapp/mihon@2cf5477dd03632af1ba30b5a1a5da0dfaedb8637
// source-api/src/main/kotlin/eu/kanade/tachiyomi/source/model/UpdateStrategy.kt
// Licensed under Apache-2.0. Doc comments removed; the entries and their order are unchanged.

package eu.kanade.tachiyomi.source.model

@Suppress("UNUSED")
enum class UpdateStrategy {
    ALWAYS_UPDATE,
    ONLY_FETCH_ONCE,
}
