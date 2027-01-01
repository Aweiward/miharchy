// Copied from mihonapp/mihon@2cf5477dd03632af1ba30b5a1a5da0dfaedb8637
// app/src/main/java/eu/kanade/tachiyomi/data/backup/models/BackupSource.kt
// Licensed under Apache-2.0. Mappers to Mihon domain types are removed; the schema is unchanged.

package eu.kanade.tachiyomi.data.backup.models

import kotlinx.serialization.Serializable
import kotlinx.serialization.protobuf.ProtoNumber

@Serializable
data class BackupSource(
    @ProtoNumber(1) var name: String = "",
    @ProtoNumber(2) var sourceId: Long,
    @ProtoNumber(3) var language: String = "",
)
