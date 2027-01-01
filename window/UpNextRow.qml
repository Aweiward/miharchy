pragma ComponentBehavior: Bound

import QtQuick

// The Library's Up next row (GLOSSARY.md), above its covers: a card for each
// of the first manga, from UpNext.cards(). A click on a card opens the manga,
// one on its play button the reader; each puts the row's cursor on the card
// first, then sends the key that does the same there.
Item {
  id: row

  required property Theme theme
  property var config: null
  property var cards: []
  // How many cards share the width, and which one has the cursor, or -1.
  property int slots: 3
  property int cursor: -1
  property color cursorColor: theme.accent
  property bool disabled: false
  property string scope: ""
  property Item tipLayer: null
  // The room left and right, so the cards line up with the covers.
  property real inset: 0

  signal picked(int index)
  signal key(var event)
  signal run(string id)

  readonly property real gap: theme.px(12)

  implicitHeight: theme.px(160)

  Row {
    id: heading
    x: row.inset
    y: row.theme.px(6)
    height: row.theme.px(22)
    spacing: row.theme.px(10)

    Text {
      id: title
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Up next"
      color: row.theme.textPrimary
      font.family: row.theme.fontFamily
      font.pixelSize: row.theme.px(15)
      font.weight: Font.DemiBold
    }

    Text {
      textFormat: Text.PlainText
      anchors.baseline: title.baseline
      text: "Resume from your latest read state"
      color: row.theme.textMuted
      font.family: row.theme.fontFamily
      font.pixelSize: row.theme.px(12)
      font.weight: Font.Medium
    }
  }

  Row {
    x: row.inset
    y: row.theme.px(38)
    spacing: row.gap

    Repeater {
      // The count: a new list would make every card again, under the pointer.
      model: Math.min(row.slots, row.cards.length)

      Clickable {
        id: tile
        required property int index
        readonly property var entry: row.cards[index] || ({ title: "", label: "", chapter: "", detail: "", done: 0, cover: "", coverFile: "" })

        theme: row.theme
        width: Math.floor((row.width - row.inset * 2 - row.gap * (row.slots - 1)) / row.slots)
        height: row.theme.px(104)
        radius: row.theme.px(12)
        restFill: row.theme.surface
        restBorder: row.theme.borderSubtle
        cursor: index === row.cursor
        cursorColor: row.cursorColor
        disabled: row.disabled
        scope: row.scope
        tipLayer: row.tipLayer
        tip: "Open " + entry.title
        command: "library.open"
        onClicked: row.picked(index)
        onKey: function(event) { row.key(event) }
        onRun: function(id) { row.run(id) }

        Cover {
          id: poster
          x: row.theme.px(10)
          anchors.verticalCenter: parent.verticalCenter
          width: row.theme.px(56)
          height: row.theme.px(84)
          theme: row.theme
          config: row.config
          source: tile.entry.cover
          file: tile.entry.coverFile
          title: tile.entry.title
          card: true
          matte: tile.fill
        }

        Column {
          anchors.left: poster.right
          anchors.right: play.left
          anchors.leftMargin: row.theme.px(14)
          anchors.rightMargin: row.theme.px(14)
          anchors.verticalCenter: parent.verticalCenter
          spacing: row.theme.px(3)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: tile.entry.label
            color: row.theme.accentText
            font.family: row.theme.fontFamily
            font.pixelSize: row.theme.px(11)
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: tile.entry.title
            color: row.theme.textPrimary
            font.family: row.theme.fontFamily
            font.pixelSize: row.theme.px(13)
            font.weight: Font.DemiBold
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: tile.entry.detail
            color: row.theme.textSecondary
            font.family: row.theme.fontFamily
            font.pixelSize: row.theme.px(12)
          }

          // The part of the manga's chapters that is read.
          Item {
            width: parent.width
            height: row.theme.px(8)

            Rectangle {
              anchors.bottom: parent.bottom
              width: parent.width
              height: row.theme.px(3)
              radius: height / 2
              color: row.theme.activeFill

              Rectangle {
                width: parent.width * tile.entry.done
                height: parent.height
                radius: height / 2
                color: row.theme.accent
              }
            }
          }
        }

        IconButton {
          id: play
          // Over the card's own click.
          z: 2
          anchors.right: parent.right
          anchors.rightMargin: row.theme.px(14)
          anchors.verticalCenter: parent.verticalCenter
          width: row.theme.px(36)
          height: width
          radius: width / 2
          theme: row.theme
          icon: "play"
          ink: row.theme.accentOn
          restFill: row.theme.accentFill
          hoverFill: row.theme.accentFillHover
          pressFill: row.theme.accentFillPressed
          // The card shows both as disabled.
          opacity: 1
          disabled: row.disabled
          scope: row.scope
          tipLayer: row.tipLayer
          tip: "Resume " + tile.entry.chapter
          command: "library.continue"
          onClicked: row.picked(tile.index)
          onKey: function(event) { row.key(event) }
          onRun: function(id) { row.run(id) }
        }
      }
    }
  }
}
