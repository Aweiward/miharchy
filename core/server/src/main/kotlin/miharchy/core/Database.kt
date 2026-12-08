package miharchy.core

import kotlinx.coroutines.ExecutorCoroutineDispatcher
import kotlinx.coroutines.async
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import java.nio.file.Path
import java.sql.Connection
import java.sql.DriverManager
import java.util.concurrent.Executors
import org.sqlite.SQLiteConfig

/**
 * The SQLite database. One connection, used from one thread, so writes never race.
 * [read] is a second, read-only connection on its own thread. WAL lets it read while the writer commits,
 * so a read through it never waits for a write (a slow fsync, a checkpoint). [readPage] is a third kind, for page lookups.
 * ponytail: one reader thread serializes the reads that use it. [readParts] splits one big read over [READERS] connections;
 * make [read] a pool if a slow one ever shows.
 */
class Database(file: Path, private val migrations: List<String> = MIGRATIONS) : AutoCloseable {
    private val connection: Connection = DriverManager.getConnection("jdbc:sqlite:$file")
    private val thread: ExecutorCoroutineDispatcher = Executors.newSingleThreadExecutor { Thread(it, "database") }.asCoroutineDispatcher()

    init {
        exec("PRAGMA journal_mode = WAL")
        exec("PRAGMA busy_timeout = 5000")
        exec("PRAGMA foreign_keys = ON")
        migrate()
    }

    /** The read-only connections, each on its own thread; [read] uses the first, [readParts] all of them at once. */
    private val readers = List(READERS) { Reader(file, it) }

    /** A reader no other route uses: a page lookup never queues behind Up next's ranking or Updates' reads (measured: 129 ms behind Up next). */
    private val pageReader = Reader(file, READERS)

    private class Reader(file: Path, n: Int) : AutoCloseable {
        val connection: Connection = DriverManager.getConnection("jdbc:sqlite:$file", SQLiteConfig().apply { setReadOnly(true); busyTimeout = 5000 }.toProperties())
        val thread: ExecutorCoroutineDispatcher = Executors.newSingleThreadExecutor { Thread(it, if (n == 0) "database-read" else "database-read-$n") }.asCoroutineDispatcher()
        override fun close() { thread.close(); connection.close() }
    }

    /** The number of migrations applied, kept in SQLite's `user_version`. */
    val schema: Int get() = connection.createStatement().use { s -> s.executeQuery("PRAGMA user_version").use { it.getInt(1) } }

    suspend fun <T> run(block: (Connection) -> T): T = withContext(thread) { block(connection) }

    /** Reads only, and sees every write committed before the call. A write still in flight is not visible yet. */
    suspend fun <T> read(block: (Connection) -> T): T = withContext(readers[0].thread) { block(readers[0].connection) }

    /**
     * [read] on a connection of its own, for the reads a page fetch makes: page lookups, the local folder, the challenge
     * settings. Keep long reads off it: one brings back the wait.
     */
    suspend fun <T> readPage(block: (Connection) -> T): T = withContext(pageReader.thread) { block(pageReader.connection) }

    /**
     * [block] for each of [n] parts (at most [READERS]), at once on a connection each; the results in order. Each part sees the
     * writes committed before its own statement, so the parts may read different snapshots.
     */
    suspend fun <T> readParts(n: Int, block: (Connection, Int) -> T): List<T> = coroutineScope {
        require(n in 1..READERS)
        (0 until n).map { i -> async(readers[i].thread) { block(readers[i].connection, i) } }.awaitAll()
    }

    /** One statement per command: sqlite-jdbc fails to reuse a statement whose last command returned rows. */
    private fun exec(sql: String) = connection.createStatement().use { it.execute(sql) }

    /** Applies each migration after `user_version`, each in its own transaction. */
    private fun migrate() {
        for (index in schema until migrations.size) {
            val sql = Database::class.java.getResource("/db/${migrations[index]}")?.readText()
                ?: error("migration ${migrations[index]} is missing")
            connection.autoCommit = false
            try {
                // ponytail: splits on ';', so a migration keeps ';' out of string literals.
                sql.lines().filterNot { it.trimStart().startsWith("--") }.joinToString("\n")
                    .split(";").map { it.trim() }.filter { it.isNotEmpty() }.forEach(::exec)
                exec("PRAGMA user_version = ${index + 1}")
                connection.commit()
            } catch (e: Exception) {
                connection.rollback()
                throw e
            } finally {
                connection.autoCommit = true
            }
        }
    }

    override fun close() {
        thread.close()
        readers.forEach { it.close() }
        pageReader.close()
        connection.close()
    }

    companion object {
        const val READERS = 4

        /** In order. Never edit one that has shipped; add the next. */
        val MIGRATIONS = listOf("0001-metas.sql", "0002-extension-store.sql", "0003-manga-chapter.sql", "0004-library.sql", "0005-downloads.sql", "0006-tracks.sql", "0007-downloads-path.sql", "0008-chapter-upload-index.sql")
    }
}
