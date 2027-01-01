// The few names QueryNodeExtensions.kt reads, so it compiles unchanged.
@file:Suppress("PackageDirectoryMismatch")

package eu.kanade.tachiyomi.ui.library

import kotlin.time.Instant

class Manga(
    val id: Long,
    val title: String,
    val author: String?,
    val artist: String?,
    val description: String?,
    val genre: List<String>?,
    val source: Long,
    val notes: String,
    val favoriteAt: Instant?,
    val fetchInterval: Int,
    val nextUpdate: Instant?,
)

class LibraryManga(val manga: Manga, val readCount: Long, val totalChapters: Long)

class LibraryItem(val libraryManga: LibraryManga, val unreadCount: Long, val sourceName: String, val sourceLanguage: String)
