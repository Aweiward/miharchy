import QtQuick
import Quickshell
import Quickshell.Io
import "Images.js" as Images
import "Model.js" as Model
import "Session.js" as Session
import "Runtime.js" as Runtime

// An Image that loads the server's own images with the access token.
// Image sends no headers, so Session.image fetches the bytes into a file in
// the runtime folder (Runtime.js; none: the image fails) and the Image
// shows that file. Images.js shares one file per URL between instances. Any
// other host loads as a plain Image, without the token.
Image {
  id: image

  property var config: null
  property string url: ""
  // The fetch or the file write failed, or the image did not decode.
  readonly property bool failed: fetchFailed || status === Image.Error
  property bool fetchFailed: false
  // The file the bytes sit in and their Content-Type, once a server image
  // loads: what the reader saves and copies.
  property string filePath: ""
  property string contentType: ""
  // The whole image's { width, height } from core's X-Image-Size, before it decodes; null when unknown.
  property var natural: null
  // The Images.js copy this instance holds, and whether that copy may stay
  // idle once this instance lets go: the reader's pages may not.
  property var held: null
  property bool keepIdle: true
  property bool background: false
  property bool writeFailed: false
  // What the Image shows, and whether the reader holds it back until it
  // knows how to show it (Crop borders): the file loads, nothing shows.
  // fileUrl is loadedUrl's: url changes a moment before the load.
  property string fileUrl: ""
  property string loadedUrl: ""
  property bool hold: false
  // Another item draws this image's texture (PageLook.qml): the image itself is hidden, and still loads and uploads.
  // The software renderer runs no shader, so there the plain image stays.
  property bool shaded: false
  opacity: shaded && GraphicsInfo.api !== GraphicsInfo.Software ? 0 : 1

  onUrlChanged: Qt.callLater(load)
  onConfigChanged: Qt.callLater(load)
  // Later, so the reader's sourceSize and sourceClipRect for the page are
  // in place before it loads.
  onHoldChanged: Qt.callLater(apply)
  // At once, so a held copy shows in the delegate's first frame.
  Component.onCompleted: load()
  Component.onDestruction: release(held)

  FileView {
    id: file
    preload: false
    blockWrites: true
    printErrors: false
    onSaveFailed: image.writeFailed = true
  }

  function show(path, type, size) {
    var m = /^(\d+)x(\d+)$/.exec(size || "")
    natural = m ? { width: Number(m[1]), height: Number(m[2]) } : null
    filePath = path
    contentType = type
    fileUrl = "file://" + path
    apply()
  }

  // An image that shows already stays while the reader works out a new way to show it.
  function apply() {
    if (!hold || String(source) !== fileUrl) source = hold ? "" : fileUrl
  }

  function fail() {
    fetchFailed = true
  }

  // FileView skips a write of the bytes it already holds: clear them first,
  // or a second fetch of one URL would write nothing.
  function write(path, data) {
    writeFailed = false
    file.path = path
    file.setText("")
    file.setData(data)
    return !writeFailed
  }

  // FileView skips a write of the text it already holds, and this one may
  // never have written this file.
  function empty(path) {
    file.path = path
    file.setText(" ")
    file.setText("")
  }

  function release(copy) {
    if (copy) Images.release(Images.shared(Runtime.folder() + "/images/", Quickshell.processId), copy, image, keepIdle)
  }

  // The new copy is held before the old one goes, so a reload of the same
  // URL keeps its file.
  function load() {
    var old = held
    held = null
    fileUrl = ""
    loadedUrl = url
    source = ""
    filePath = ""
    contentType = ""
    natural = null
    fetchFailed = false
    var server = Model.serverImageUrl(config, url)
    if (!server) {
      fileUrl = url
      apply()
    } else if (!Runtime.folder()) {
      fail()
    } else {
      var c = config
      var bg = background
      held = Images.hold(Images.shared(Runtime.folder() + "/images/", Quickshell.processId), server, image, function(u, done) { Session.image(c, u, done, bg) }, bg)
    }
    release(old)
  }
}
