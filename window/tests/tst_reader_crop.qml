import QtQuick
import QtTest
import CropFixture
import ".."
import "../Chapters.js" as Chapters
import "../Prefs.js" as Prefs
import "../Reader.js" as Reader
import "../Settings.js" as Settings

// Verifies the QML pager renders the entire cropped box of small and large pages
// across fit modes without cutting off content or padding out-of-bounds pixels.
// tests/reader-crop.test.js runs this file.
Item {
  id: win
  width: 1280
  height: 800

  Theme { id: look }

  ReaderView {
    id: reader
    anchors.fill: parent
    theme: look
    config: ({ url: "http://127.0.0.1:9", secret: "" })
    values: Settings.defaults()
  }

  function openPage(url, natW, natH, fitMode, cropOn) {
    const chs = [{ id: 101, name: "Chapter 1", number: 1, read: false, bookmarked: false, downloaded: false, scanlator: "" }]
    const table = Chapters.PREFS.concat(Chapters.SCANLATOR_PREFS)
    reader.values = Object.assign({}, Settings.defaults(), {
      pageFit: fitMode,
      cropBordersPaged: cropOn,
      autoLevels: false,
      smartBackground: false,
      preloadNextChapter: false
    })
    reader.original = false
    reader.source = { chapters: chs, prefs: Prefs.defaults(table) }
    reader.pagesSeq++
    let st = Reader.open(1, chs, 101, "paged-rtl", false, "Crop Test", false, "paged-rtl", "paged-rtl")
    st = Reader.reduce(st, {
      type: "pages",
      reply: { state: "ok", data: { chapter: st.chapters[0], pages: [url] } },
      config: { url: "http://127.0.0.1:9", secret: "" },
      now: Date.now()
    })
    const sizes = {}
    if (natW > 0 && natH > 0) sizes[url] = { width: natW, height: natH }
    const scans = {}
    scans[url] = { page: { x: 0.1, y: 0.1, width: 0.8, height: 0.8 }, strip: { x: 0.1, y: 0, width: 0.8, height: 1 }, halves: null, levels: { page: null, strip: null, halves: null } }
    reader.pageSizes = sizes
    reader.scans = scans
    reader.reader = st
    reader.hudEvent({ type: "hide" })
  }

  function isRed(c) { return c.r > 0.7 && c.g < 0.3 && c.b < 0.3 }
  function isGreen(c) { return c.g > 0.5 && c.r < 0.3 && c.b < 0.3 }
  function isOrange(c) { return c.r > 0.8 && c.g > 0.4 && c.g < 0.7 && c.b < 0.5 }
  function isWhite(c) { return c.r > 0.9 && c.g > 0.9 && c.b > 0.9 }

  TestCase {
    name: "ReaderCrop"
    when: windowShown

    function readyImage() {
      tryVerify(function() {
        const im = reader.shownImage()
        return im !== null && im.status === Image.Ready && im.implicitWidth > 0
      }, 3000)
      wait(50)
      return reader.shownImage()
    }

    function test_small_page_screen_fit() {
      win.openPage(CropFixture.smallUrl, 400, 600, "screen", true)
      const im = readyImage()
      const pt = im.mapToItem(reader, 0, 0)
      const x0 = Math.round(pt.x), y0 = Math.round(pt.y)
      const w = Math.round(im.width), h = Math.round(im.height)
      const g = grabImage(reader)
      verify(win.isRed(g.pixel(x0 + 3, y0 + Math.floor(h / 2))), "left edge is content red, got " + g.pixel(x0 + 3, y0 + Math.floor(h / 2)))
      verify(win.isRed(g.pixel(x0 + Math.floor(w / 2), y0 + 3)), "top edge is content red, got " + g.pixel(x0 + Math.floor(w / 2), y0 + 3))
      verify(win.isOrange(g.pixel(x0 + Math.floor(w / 2), y0 + Math.floor(h / 2))), "center is orange, got " + g.pixel(x0 + Math.floor(w / 2), y0 + Math.floor(h / 2)))
      verify(win.isGreen(g.pixel(x0 + w - 4, y0 + Math.floor(h / 2))), "right edge is content green, got " + g.pixel(x0 + w - 4, y0 + Math.floor(h / 2)))
      verify(win.isGreen(g.pixel(x0 + Math.floor(w / 2), y0 + h - 4)), "bottom edge is content green, got " + g.pixel(x0 + Math.floor(w / 2), y0 + h - 4))
      compare(im.sourceSize, Qt.size(0, 0))
      compare(im.sourceClipRect, Qt.rect(40, 60, 320, 480))
      compare(im.implicitWidth, 320)
      compare(im.implicitHeight, 480)
    }

    function test_small_page_width_fit() {
      win.openPage(CropFixture.smallUrl, 400, 600, "width", true)
      const im = readyImage()
      const g = grabImage(reader)
      verify(win.isRed(g.pixel(4, 400)), "left edge is content red, got " + g.pixel(4, 400))
      verify(win.isRed(g.pixel(640, 4)), "top edge is content red, got " + g.pixel(640, 4))
      verify(win.isOrange(g.pixel(640, 400)), "center is orange, got " + g.pixel(640, 400))
      verify(win.isGreen(g.pixel(1275, 400)), "right edge is content green, got " + g.pixel(1275, 400))
      compare(im.sourceSize, Qt.size(0, 0))
      compare(im.sourceClipRect, Qt.rect(40, 60, 320, 480))
      compare(im.implicitWidth, 320)
      compare(im.implicitHeight, 480)
    }

    function test_small_page_crop_off() {
      win.openPage(CropFixture.smallUrl, 400, 600, "screen", false)
      const im = readyImage()
      const pt = im.mapToItem(reader, 0, 0)
      const x0 = Math.round(pt.x), y0 = Math.round(pt.y)
      const w = Math.round(im.width), h = Math.round(im.height)
      compare(im.sourceClipRect, Qt.rect(0, 0, 0, 0))
      compare(im.implicitWidth, 400)
      compare(im.implicitHeight, 600)
      const g = grabImage(reader)
      verify(win.isWhite(g.pixel(x0 + 3, y0 + Math.floor(h / 2))), "crop off shows white left margin, got " + g.pixel(x0 + 3, y0 + Math.floor(h / 2)))
      verify(win.isWhite(g.pixel(x0 + w - 4, y0 + Math.floor(h / 2))), "crop off shows white right margin, got " + g.pixel(x0 + w - 4, y0 + Math.floor(h / 2)))
    }

    function test_big_page_screen_fit() {
      win.openPage(CropFixture.bigUrl, 2000, 3000, "screen", true)
      const im = readyImage()
      const pt = im.mapToItem(reader, 0, 0)
      const x0 = Math.round(pt.x), y0 = Math.round(pt.y)
      const w = Math.round(im.width), h = Math.round(im.height)
      compare(im.sourceSize, Qt.size(0, 1000))
      compare(im.sourceClipRect, Qt.rect(67, 100, 533, 800))
      const g = grabImage(reader)
      verify(win.isRed(g.pixel(x0 + 3, y0 + Math.floor(h / 2))), "big left edge is red, got " + g.pixel(x0 + 3, y0 + Math.floor(h / 2)))
      verify(win.isGreen(g.pixel(x0 + w - 4, y0 + Math.floor(h / 2))), "big right edge is green, got " + g.pixel(x0 + w - 4, y0 + Math.floor(h / 2)))
    }

    function test_big_page_original_toggle_preserves_natural_size() {
      win.openPage(CropFixture.bigUrl, 2000, 3000, "screen", true)
      readyImage()
      // Toggle O off then on: the downscaled uncropped decode must not overwrite pageSizes.
      reader.run("reader.original")
      readyImage()
      reader.run("reader.original")
      reader.hudEvent({ type: "hide" })
      reader.values = Object.assign({}, reader.values, { pageFit: "width" })
      const im = readyImage()
      compare(im.sourceSize, Qt.size(1600, 0))
      compare(im.sourceClipRect, Qt.rect(160, 240, 1280, 1920))
      const g = grabImage(reader)
      verify(win.isRed(g.pixel(4, 400)), "big width left edge is red, got " + g.pixel(4, 400))
      verify(win.isRed(g.pixel(640, 4)), "big width top edge is red, got " + g.pixel(640, 4))
      verify(win.isGreen(g.pixel(1275, 400)), "big width right edge is green, got " + g.pixel(1275, 400))
    }

    function test_big_page_unknown_size_with_crop_on() {
      // No preset pageSizes (like AVIF/JXL/HEIF where core sends no X-Image-Size).
      win.openPage(CropFixture.bigUnknownUrl, 0, 0, "screen", true)
      tryVerify(function() {
        const im = reader.shownImage()
        const s = reader.pageSizes[CropFixture.bigUnknownUrl]
        return im !== null && im.status === Image.Ready && s && s.width > 0 && im.sourceClipRect.width > 0
      }, 3000)
      wait(50)
      const im = reader.shownImage()
      const s = reader.pageSizes[CropFixture.bigUnknownUrl]
      compare(s.width, 2000)
      compare(s.height, 3000)
      compare(im.sourceSize, Qt.size(0, 1000))
      compare(im.sourceClipRect, Qt.rect(67, 100, 533, 800))
      const pt = im.mapToItem(reader, 0, 0)
      const x0 = Math.round(pt.x), y0 = Math.round(pt.y)
      const w = Math.round(im.width), h = Math.round(im.height)
      const g = grabImage(reader)
      verify(win.isRed(g.pixel(x0 + 3, y0 + Math.floor(h / 2))), "unknown-size big left edge is red, got " + g.pixel(x0 + 3, y0 + Math.floor(h / 2)))
      verify(win.isRed(g.pixel(x0 + Math.floor(w / 2), y0 + 3)), "unknown-size big top edge is red, got " + g.pixel(x0 + Math.floor(w / 2), y0 + 3))
      verify(win.isOrange(g.pixel(x0 + Math.floor(w / 2), y0 + Math.floor(h / 2))), "unknown-size big center is orange, got " + g.pixel(x0 + Math.floor(w / 2), y0 + Math.floor(h / 2)))
      verify(win.isGreen(g.pixel(x0 + w - 4, y0 + Math.floor(h / 2))), "unknown-size big right edge is green, got " + g.pixel(x0 + w - 4, y0 + Math.floor(h / 2)))
      verify(win.isGreen(g.pixel(x0 + Math.floor(w / 2), y0 + h - 4)), "unknown-size big bottom edge is green, got " + g.pixel(x0 + Math.floor(w / 2), y0 + h - 4))
    }
  }
}
