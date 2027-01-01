pragma ComponentBehavior: Bound

import QtQuick
import "Model.js" as Model

// A manga cover. With no cover URL, or one that fails to load, it shows
// the title on a themed tile instead.
Rectangle {
  id: cover

  required property Theme theme
  property var config: null
  property string source: ""
  // Core's 512 px grid file for this cover, read straight from core's data folder (mode 700) with no request.
  property string file: ""
  property string title: ""
  property bool current: false
  // The image's URL and the file it loaded from, for Scan.accent.
  readonly property string imageUrl: image.url
  readonly property string loadedUrl: image.loadedUrl
  readonly property string fileUrl: image.fileUrl
  // The badges, top left: the unread and the downloaded chapters, then the
  // source's language, as Mihon's; 0 and "" show nothing.
  property int badge: 0
  property int downloads: 0
  property string lang: ""

  // The card look: round corners on a flat matte, a ring outside the cover for
  // the cursor, and a wash and a check over a selected one.
  property bool card: false
  property bool selected: false
  // theme.cursorIdle while the pane has the keys.
  property color cursorColor: theme.accent
  // What a card lies on, which its corners take.
  property color matte: theme.canvas
  // Round corners from a mask (cover.frag), for a cover on more than one color. One
  // cover, never a grid: each mask is a draw of its own.
  property bool masked: false
  readonly property bool cut: card && masked && GraphicsInfo.api !== GraphicsInfo.Software
  // The width the image decodes at, when it is not the cover's own.
  property real decodeWidth: 0
  property int corner: card ? theme.px(8) : 0
  // Half the corner covers what lies outside the round one.
  readonly property int mat: Math.ceil(corner / 2)

  radius: cut ? corner : 0
  color: card ? theme.surface : Qt.alpha(theme.textPrimary, 0.06)
  border.width: current && !card ? 2 : 0
  border.color: theme.accent
  // The card's ring lies outside, and a cropped image stays inside its item.
  clip: !card

  ServerImage {
    id: image
    anchors.fill: parent
    anchors.margins: cover.border.width
    visible: !placeholder.visible
    config: cover.config
    url: Model.coverAt(cover.source, cover.decodeWidth || width, Screen.devicePixelRatio, cover.file)
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    sourceSize.width: cover.decodeWidth || width
    shaded: cover.cut
  }

  Loader {
    anchors.fill: parent
    active: cover.cut
    sourceComponent: ShaderEffect {
      property var source: image
      readonly property size box: Qt.size(width, height)
      // What of the image the crop shows.
      readonly property size span: Qt.size(width / Math.max(1, image.paintedWidth), height / Math.max(1, image.paintedHeight))
      readonly property real radius: cover.corner
      readonly property real dpr: Screen.devicePixelRatio
      visible: image.visible && image.status === Image.Ready
      fragmentShader: "cover.frag.qsb"
    }
  }

  Text {
    id: placeholder
    textFormat: Text.PlainText
    anchors.fill: parent
    anchors.margins: Math.min(cover.theme.fontSize * 0.5, cover.width / 10)
    visible: Model.placeholder(cover.source, image.failed)
    text: cover.title
    color: cover.theme.textMuted
    font.family: cover.theme.fontFamily
    font.pixelSize: cover.width < cover.theme.fontSize * 6 ? cover.theme.fontSmall * 0.7 : cover.theme.fontSmall
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    wrapMode: Text.Wrap
    elide: Text.ElideRight
  }

  Row {
    x: cover.theme.px(8)
    y: cover.theme.px(8)
    z: 4
    spacing: cover.theme.px(4)

    Badge { theme: cover.theme; text: cover.badge > 0 ? cover.badge : "" }
    Badge { theme: cover.theme; text: cover.downloads > 0 ? cover.downloads : ""; color: cover.theme.download; ink: cover.theme.badgeInk }
    Badge { theme: cover.theme; text: cover.lang; color: cover.theme.elevated; ink: cover.theme.textPrimary }
  }

  // Over the image and the owner's own items, under the corners.
  Loader {
    anchors.fill: parent
    z: 1
    active: cover.selected
    sourceComponent: Rectangle { color: cover.theme.accentWash }
  }

  // Round corners with no mask: a matte border around the cover, whose inside
  // corner is the round one.
  Rectangle {
    anchors.fill: parent
    anchors.margins: -cover.mat
    z: 2
    visible: cover.card && !cover.cut
    color: "transparent"
    radius: cover.corner + cover.mat
    border.width: cover.mat
    border.color: cover.matte
  }

  Rectangle {
    anchors.fill: parent
    anchors.margins: -4
    z: 3
    visible: cover.card && cover.current
    color: "transparent"
    radius: cover.corner + 4
    border.width: 2
    border.color: cover.cursorColor
  }

  Loader {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: cover.theme.px(8)
    z: 4
    active: cover.selected
    sourceComponent: Rectangle {
      width: cover.theme.px(26)
      height: width
      radius: cover.theme.px(6)
      color: cover.theme.accentFill

      Icon {
        anchors.centerIn: parent
        name: "check"
        color: cover.theme.accentOn
        size: cover.theme.px(16)
      }
    }
  }
}
