// Copied from mihonapp/mihon@2cf5477dd03632af1ba30b5a1a5da0dfaedb8637
// app/src/main/java/eu/kanade/tachiyomi/data/backup/models/BackupChapter.kt
// Licensed under Apache-2.0. Mappers to Mihon domain types are removed; the schema is unchanged.

package eu.kanade.tachiyomi.data.backup.models

import kotlinx.serialization.Serializable
import kotlinx.serialization.protobuf.ProtoNumber
import mihon.core.common.extensions.JsonObjectEmptyBytes

@Serializable
class BackupChapter(
    // in 1.x some of these values have different names
    // url is called key in 1.x
    @ProtoNumber(1) var url: String,
    @ProtoNumber(2) var name: String,
    @ProtoNumber(3) var scanlator: String? = null,
    @ProtoNumber(4) var read: Boolean = false,
    @ProtoNumber(5) var bookmark: Boolean = false,
    // lastPageRead is called progress in 1.x
    @ProtoNumber(6) var lastPageRead: Long = 0,
    @ProtoNumber(7) var dateFetch: Long = 0,
    @ProtoNumber(8) var dateUpload: Long = 0,
    // chapterNumber is called number is 1.x
    @ProtoNumber(9) var chapterNumber: Float = 0F,
    @ProtoNumber(10) var sourceOrder: Long = 0,
    // @ProtoNumber(11) var lastModifiedAt: Long, artifact of the abandoned sync attempt
    // @ProtoNumber(12) var version: Long, artifact of the abandoned sync attempt
    @ProtoNumber(13) var memo: ByteArray = JsonObjectEmptyBytes,
    @ProtoNumber(14) var volume: String? = null,
    @ProtoNumber(15) var number: String? = null,
    @ProtoNumber(16) var scanlators: List<String> = emptyList(),
    @ProtoNumber(17) var language: String? = null,
    @ProtoNumber(18) var contentAccess: Int = 0,
    @ProtoNumber(19) var note: String? = null,
    @ProtoNumber(20) var unlockAt: Long? = null,
    @ProtoNumber(21) var thumbnailUrl: String? = null,
    @ProtoNumber(22) var thumbnailAspectRatio: Double = 1.0,
    @ProtoNumber(23) var views: Long? = null,
    @ProtoNumber(24) var likes: Long? = null,
    @ProtoNumber(25) var hasMusic: Boolean = false,
)
