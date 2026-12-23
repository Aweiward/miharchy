package miharchy.core

import java.awt.RenderingHints
import java.awt.image.BufferedImage
import java.awt.image.DataBufferByte
import java.awt.image.DataBufferInt
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.lang.foreign.Arena
import java.lang.foreign.FunctionDescriptor
import java.lang.foreign.Linker
import java.lang.foreign.MemoryLayout
import java.lang.foreign.MemorySegment
import java.lang.foreign.SymbolLookup
import java.lang.foreign.ValueLayout.ADDRESS
import java.lang.foreign.ValueLayout.JAVA_BYTE
import java.lang.foreign.ValueLayout.JAVA_INT
import java.lang.foreign.ValueLayout.JAVA_LONG
import java.lang.invoke.MethodHandle
import java.nio.channels.FileChannel
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardOpenOption
import java.util.concurrent.atomic.AtomicLong
import javax.imageio.IIOImage
import javax.imageio.ImageIO
import javax.imageio.ImageWriteParam

/**
 * A grid cell gets the one grid file, made ahead of time ([Browse.shrinkCovers]); a wider cover, as the manga page shows, comes in
 * 128 px steps up to 1024, so the window's image cache keys stay stable while a window resizes.
 */
const val THUMB_GRID = 512
const val THUMB_STEP = 128
const val THUMB_MAX = 1024

/** The image's width and height from its header, without decoding it; null when ImageIO cannot read it. */
fun imageSize(bytes: ByteArray): Pair<Int, Int>? = try {
    ImageIO.createImageInputStream(ByteArrayInputStream(bytes))?.use { input ->
        val reader = ImageIO.getImageReaders(input).asSequence().firstOrNull() ?: return null
        try {
            reader.setInput(input, true, true)
            reader.getWidth(0) to reader.getHeight(0)
        } finally {
            reader.dispose()
        }
    }
} catch (e: Exception) {
    null
}

/**
 * glibc raises its mmap threshold to the size of each big block freed (up to 32 MB) and keeps blocks below it, freed, in the
 * arena of the thread that made them. Decoding covers of up to 10 MB then leaves each arena holding what it freed. A threshold
 * set by mallopt stays put, so every decode buffer of 256 KB or more is its own mmap and goes back to the system when freed.
 * Returns null when the thresholds are pinned, else why not (the call never throws).
 */
fun pinMallocThresholds(): String? {
    return try {
        val linker = Linker.nativeLinker()
        val mallopt = linker.downcallHandle(linker.defaultLookup().find("mallopt").get(), FunctionDescriptor.of(JAVA_INT, JAVA_INT, JAVA_INT))
        mallopt.invoke(-3, 256 * 1024) // M_MMAP_THRESHOLD
        mallopt.invoke(-1, 128 * 1024) // M_TRIM_THRESHOLD: its default, which the dynamic threshold may already have doubled
        null
    } catch (e: Exception) {
        e.toString()
    } catch (e: LinkageError) {
        e.toString()
    }
}

/** How many JPEG covers libturbojpeg decoded; a test reads it to see the fast path ran. */
internal val turboJpegDecodes = AtomicLong()

/**
 * The most native memory one scaled turbojpeg decode may take (w*h*3). The largest cover the bench fixtures hold is 2880x4096,
 * 35 MB undownscaled; 64 MiB is nearly twice that. A cover over it, by what its header claims, decodes through ImageIO, which
 * subsamples on the heap within the same budget, instead: the header comes from a source's server, and native memory sits
 * outside -Xmx.
 */
private const val DECODE_MAX_BYTES = 64L shl 20

/** How many JPEG covers turbojpeg refused for claiming a decode over [DECODE_MAX_BYTES]; a test reads it to see the cap held. */
internal val turboJpegRefusals = AtomicLong()

/** Why [turbo] is null, for [coverDecodePath]. java.lang.foreign is a preview API in JDK 21 and final from 22, so a JDK 21 may land here. */
private var turboFailure: String? = null

/** One line for the start-up log: which decoder JPEG covers use, and whether glibc's malloc thresholds are pinned. */
fun coverDecodePath(pinFailure: String?): String =
    (if (turbo != null) "JPEG covers: libturbojpeg through java.lang.foreign" else "JPEG covers: ImageIO (libturbojpeg unusable: $turboFailure)") +
        (if (pinFailure == null) "; malloc thresholds pinned" else "; malloc thresholds not pinned ($pinFailure)")

/** libturbojpeg's tj3 calls by name, and its DCT scaling factors as num to denom; null when the library or a symbol is missing. */
private val turbo: Pair<Map<String, MethodHandle>, List<Pair<Int, Int>>>? by lazy {
    try {
        val lib = SymbolLookup.libraryLookup("libturbojpeg.so.0", Arena.global())
        val sig = mapOf(
            "tj3Init" to FunctionDescriptor.of(ADDRESS, JAVA_INT),
            "tj3DecompressHeader" to FunctionDescriptor.of(JAVA_INT, ADDRESS, ADDRESS, JAVA_LONG),
            "tj3Get" to FunctionDescriptor.of(JAVA_INT, ADDRESS, JAVA_INT),
            "tj3GetScalingFactors" to FunctionDescriptor.of(ADDRESS, ADDRESS),
            "tj3SetScalingFactor" to FunctionDescriptor.of(JAVA_INT, ADDRESS, MemoryLayout.structLayout(JAVA_INT, JAVA_INT)),
            "tj3Decompress8" to FunctionDescriptor.of(JAVA_INT, ADDRESS, ADDRESS, JAVA_LONG, ADDRESS, JAVA_INT, JAVA_INT),
            "tj3Destroy" to FunctionDescriptor.ofVoid(ADDRESS),
        )
        val calls = sig.mapValues { (name, fd) -> Linker.nativeLinker().downcallHandle(lib.find(name).get(), fd) }
        val count = Arena.global().allocate(JAVA_INT)
        val list = (calls.getValue("tj3GetScalingFactors").invoke(count) as MemorySegment).reinterpret(count.get(JAVA_INT, 0) * 8L)
        calls to (0 until count.get(JAVA_INT, 0)).map { list.get(JAVA_INT, it * 8L) to list.get(JAVA_INT, it * 8L + 4) }
    } catch (e: Exception) {
        turboFailure = e.toString()
        null
    } catch (e: LinkageError) {
        turboFailure = e.toString()
        null
    }
}

/**
 * A JPEG file decoded by libturbojpeg straight to the smallest DCT scale still [width] wide, or null on any trouble
 * (no library, not a JPEG it likes, CMYK, a tj3 error, a decode over [DECODE_MAX_BYTES]): the caller then falls back to ImageIO. The file is read into
 * native memory, not onto the heap. Each call makes its own tjhandle, which is not thread-safe, and the covers shrink
 * on threads of their own; init is microseconds.
 */
private fun turboDecode(file: Path, width: Int): BufferedImage? {
    val (tj, scales) = turbo ?: return null
    return try {
        Arena.ofConfined().use { arena ->
            val jpeg = read(file, arena) ?: return null
            val handle = tj.getValue("tj3Init").invoke(1) as MemorySegment // TJINIT_DECOMPRESS
            if (handle.address() == 0L) return null
            try {
                val length = jpeg.byteSize()
                if (tj.getValue("tj3DecompressHeader").invoke(handle, jpeg, length) as Int != 0) return null
                val full = tj.getValue("tj3Get").invoke(handle, 5) as Int // TJPARAM_JPEGWIDTH
                val tall = tj.getValue("tj3Get").invoke(handle, 6) as Int // TJPARAM_JPEGHEIGHT
                val cmykOrYcck = (tj.getValue("tj3Get").invoke(handle, 8) as Int).let { it == 3 || it == 4 } // TJPARAM_COLORSPACE: TJCS_CMYK, TJCS_YCCK
                if (cmykOrYcck || full <= width) return null
                val (num, denom) = scales.filter { (n, d) -> (full * n + d - 1) / d >= width }.minBy { (n, d) -> n.toDouble() / d }
                val factor = arena.allocate(8).apply { set(JAVA_INT, 0, num); set(JAVA_INT, 4, denom) }
                if (tj.getValue("tj3SetScalingFactor").invoke(handle, factor) as Int != 0) return null
                val w = (full * num + denom - 1) / denom
                val h = (tall * num + denom - 1) / denom
                if (w.toLong() * h * 3 > DECODE_MAX_BYTES) { turboJpegRefusals.incrementAndGet(); return null }
                val pixels = arena.allocate(w.toLong() * h * 3)
                if (tj.getValue("tj3Decompress8").invoke(handle, jpeg, length, pixels, 0, 1) as Int != 0) return null // pitch 0, TJPF_BGR
                val img = BufferedImage(w, h, BufferedImage.TYPE_3BYTE_BGR)
                MemorySegment.copy(pixels, JAVA_BYTE, 0, (img.raster.dataBuffer as DataBufferByte).data, 0, w * h * 3)
                turboJpegDecodes.incrementAndGet()
                img
            } finally {
                tj.getValue("tj3Destroy").invoke(handle)
            }
        }
    } catch (e: Exception) {
        null
    } catch (e: LinkageError) {
        null
    }
}

/** The most pixels a WebP may have to decode through ImageIO, which builds the whole frame on the heap whatever it skips. */
private const val WEBP_HEAP_MAX_PIXELS = 4_000_000L

/**
 * The most pixels a thumbnail may hold on the heap, decoded or scaled: 32 MB each, so both shrink threads fit in core's
 * heap. A cover over it serves its original. It matters: an OutOfMemoryError exits core, and core shrinks covers at start.
 */
private const val HEAP_MAX_PIXELS = 8_000_000L

/** libwebp's two calls the covers need; null when the library or a symbol is missing. */
private val webp: Pair<MethodHandle, MethodHandle>? by lazy {
    try {
        val lib = SymbolLookup.libraryLookup("libwebp.so.7", Arena.global())
        fun call(name: String, fd: FunctionDescriptor) = Linker.nativeLinker().downcallHandle(lib.find(name).get(), fd)
        call("WebPGetInfo", FunctionDescriptor.of(JAVA_INT, ADDRESS, JAVA_LONG, ADDRESS, ADDRESS)) to
            call("WebPDecodeBGRAInto", FunctionDescriptor.of(ADDRESS, ADDRESS, JAVA_LONG, ADDRESS, JAVA_LONG, JAVA_INT))
    } catch (e: Exception) {
        null
    } catch (e: LinkageError) {
        null
    }
}

/**
 * A WebP file decoded by libwebp into native memory, with only every skipped row and column copied to the heap. Null on any
 * trouble (no library, not a still WebP, no wider than [width], a decode over [DECODE_MAX_BYTES]).
 */
private fun webpDecode(file: Path, width: Int): BufferedImage? {
    val (info, decode) = webp ?: return null
    return try {
        Arena.ofConfined().use { arena ->
            val data = read(file, arena) ?: return null
            val size = arena.allocate(8)
            if (info.invoke(data, data.byteSize(), size, size.asSlice(4)) as Int == 0) return null
            val full = size.get(JAVA_INT, 0)
            val tall = size.get(JAVA_INT, 4)
            if (full <= width || full.toLong() * tall * 4 > DECODE_MAX_BYTES) return null
            val pixels = arena.allocate(full.toLong() * tall * 4, 4)
            if ((decode.invoke(data, data.byteSize(), pixels, pixels.byteSize(), full * 4) as MemorySegment).address() == 0L) return null
            val skip = imageIoSkip(full, tall, width)
            val w = (full + skip - 1) / skip
            val h = (tall + skip - 1) / skip
            if (w.toLong() * h > HEAP_MAX_PIXELS) return null
            val alpha = (3 until pixels.byteSize() step 4).any { pixels.get(JAVA_BYTE, it) != (-1).toByte() }
            val img = BufferedImage(w, h, if (alpha) BufferedImage.TYPE_INT_ARGB else BufferedImage.TYPE_INT_RGB)
            // BGRA bytes read as a little-endian int are the ARGB a BufferedImage takes.
            val argb = (img.raster.dataBuffer as DataBufferInt).data
            for (i in argb.indices) argb[i] = pixels.get(JAVA_INT, ((i / w) * skip.toLong() * full + (i % w) * skip) * 4)
            img
        }
    } catch (e: Exception) {
        null
    } catch (e: LinkageError) {
        null
    }
}

/** The whole file in native memory, or null when it ends early. */
private fun read(file: Path, arena: Arena): MemorySegment? = FileChannel.open(file, StandardOpenOption.READ).use { ch ->
    val data = arena.allocate(ch.size())
    val buf = data.asByteBuffer()
    while (buf.hasRemaining() && ch.read(buf) >= 0) Unit
    data.takeUnless { buf.hasRemaining() }
}

/**
 * The rows and columns ImageIO skips: down to twice [width], and further while the decode would pass [DECODE_MAX_BYTES] at
 * 4 bytes a pixel (a 16-bit PNG takes twice that). A tall, narrow cover would otherwise decode whole onto the heap.
 */
internal fun imageIoSkip(full: Int, tall: Int, width: Int): Int {
    var skip = maxOf(1, full / (width * 2))
    while (((full + skip - 1) / skip).toLong() * ((tall + skip - 1) / skip) * 4 > DECODE_MAX_BYTES) skip++
    return skip
}

fun thumbWidth(asked: Int) = ((maxOf(asked, THUMB_GRID) + THUMB_STEP - 1) / THUMB_STEP * THUMB_STEP).coerceAtMost(THUMB_MAX)

/** True when the file starts with a JPEG's SOI marker. */
private fun isJpeg(file: Path): Boolean = try {
    Files.newInputStream(file).use { it.read() == 0xFF && it.read() == 0xD8 }
} catch (e: IOException) {
    false
}

/**
 * The cover file as an image [width] pixels wide: a JPEG, or a PNG when it has transparency. Null when ImageIO cannot read
 * the file or the image is no wider. The file is read from disk, never whole onto the heap. A JPEG decodes at a DCT scale
 * in libturbojpeg and a WebP in libwebp's native memory; any other format decodes with its rows and columns skipped down to
 * twice the width. Then it scales bilinearly. A large WebP that libwebp did not decode answers null, so the original is served.
 */
fun thumbnail(file: Path, width: Int): ByteArray? {
    val source = (if (isJpeg(file)) turboDecode(file, width) else webpDecode(file, width)) ?: try {
        ImageIO.createImageInputStream(file.toFile())?.use { input ->
            val reader = ImageIO.getImageReaders(input).asSequence().firstOrNull() ?: return null
            try {
                reader.setInput(input, true, true)
                val full = reader.getWidth(0)
                if (full <= width) return null
                if (reader.formatName.equals("webp", true) && full.toLong() * reader.getHeight(0) > WEBP_HEAP_MAX_PIXELS) return null
                val param = reader.defaultReadParam
                val skip = imageIoSkip(full, reader.getHeight(0), width)
                if (skip > 1) param.setSourceSubsampling(skip, skip, 0, 0)
                reader.read(0, param)
            } finally {
                reader.dispose()
            }
        }
    } catch (e: Exception) {
        null
    } ?: return null
    val alpha = source.colorModel.hasAlpha()
    val height = maxOf(1, Math.round(source.height.toDouble() * width / source.width).toInt())
    if (width.toLong() * height > HEAP_MAX_PIXELS) return null
    val out = BufferedImage(width, height, if (alpha) BufferedImage.TYPE_INT_ARGB else BufferedImage.TYPE_INT_RGB)
    out.createGraphics().apply {
        setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR)
        setRenderingHint(RenderingHints.KEY_RENDERING, RenderingHints.VALUE_RENDER_QUALITY)
        drawImage(source, 0, 0, width, height, null)
        dispose()
    }
    val writer = ImageIO.getImageWritersByFormatName(if (alpha) "png" else "jpeg").next()
    return ByteArrayOutputStream().use { bytesOut ->
        ImageIO.createImageOutputStream(bytesOut).use { stream ->
            writer.output = stream
            val param = writer.defaultWriteParam
            if (!alpha) param.apply { compressionMode = ImageWriteParam.MODE_EXPLICIT; compressionQuality = 0.85f }
            writer.write(null, IIOImage(out, null, null), param)
            writer.dispose()
        }
        bytesOut.toByteArray()
    }
}
