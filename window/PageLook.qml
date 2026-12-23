import QtQuick
import "Reader.js" as Reader

// A page image drawn through look.frag, straight from the image's own texture: a wide strip page's turn or split, Auto
// levels, then the color look (Reader.look). No layer, so a filter adds no texture. The image under it hides itself
// (ServerImage.shaded) and stays the texture's owner.
ShaderEffect {
  property var source
  required property var look
  // Auto levels: Scan.effect's stretch, or null.
  property var stretch: null
  // The Reader.WIDE_OPS operation, "" for none.
  property string wideOp: ""
  readonly property real sat: look.sat
  readonly property real invert: look.invert ? 1 : 0
  readonly property real gain: look.gain
  readonly property vector4d tint: Qt.vector4d(look.rgba[0], look.rgba[1], look.rgba[2], look.rgba[3])
  readonly property real mode: look.mode
  readonly property real op: Reader.WIDE_OPS.indexOf(wideOp)
  readonly property real levelGain: stretch ? 1 + stretch.contrast : 1
  readonly property real levelBase: stretch ? 0.5 + stretch.brightness - 0.5 * levelGain : 0
  fragmentShader: "look.frag.qsb"
}
