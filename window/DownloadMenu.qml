pragma ComponentBehavior: Bound

import QtQuick
import "Chapters.js" as Chapters
import "Commands.js" as Commands

// Mihon's download menu (Chapters.DOWNLOADS) for one manga (MangaDetail.qml).
// The owner keeps the cursor and the note; counting opens the number field,
// whose keys go to key(). One click on a row runs it.
Panel {
  id: menu

  property int cursor: 0
  property bool counting: false
  property string note: ""
  // The height the rows may take; past it they scroll.
  property real room: Infinity

  signal moved(int index)
  // The number typed, as text.
  signal counted(string text)

  title: "Download"
  closeCommand: "manga.downloadsClose"

  onCountingChanged: {
    if (!counting) return
    countField.text = ""
    menu.counted("")
    countField.forceActiveFocus()
    Qt.callLater(showEnd)
  }

  // The number field and the note are the last rows, and can lie below the edge.
  function showEnd() { scroll.contentY = Math.max(0, scroll.contentHeight - scroll.height) }
  onNoteChanged: if (note !== "") Qt.callLater(showEnd)

  Flickable {
    id: scroll
    x: -menu.theme.px(8)
    width: parent.width + menu.theme.px(16)
    height: Math.min(contentHeight, menu.room)
    contentHeight: rows.height
    interactive: contentHeight > height
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Column {
      id: rows
      width: parent.width

      Repeater {
        model: Chapters.DOWNLOADS

        OptionRow {
          required property var modelData
          required property int index
          width: parent.width
          theme: menu.theme
          text: modelData.label
          current: index === menu.cursor
          disabled: menu.counting
          command: "manga.downloadsChoose"
          scope: menu.scope
          onClicked: menu.moved(index)
          onKey: function(event) { menu.key(event) }
          onRun: function(id) { menu.run(id) }
        }
      }

      Row {
        x: menu.theme.px(8)
        visible: menu.counting
        topPadding: menu.theme.px(8)
        spacing: menu.theme.px(8)

        Field {
          theme: menu.theme
          width: menu.theme.px(menu.width < menu.theme.px(340) ? 80 : 130)
          input: countField
          placeholder: "How many"

          TextInput {
            id: countField
            anchors.fill: parent
            verticalAlignment: TextInput.AlignVCenter
            color: menu.theme.textPrimary
            selectionColor: menu.theme.accentWash
            selectedTextColor: menu.theme.textPrimary
            font.family: menu.theme.fontFamily
            font.pixelSize: menu.theme.px(13)
            onTextChanged: menu.counted(text)
            Keys.onPressed: function(event) { menu.key(event) }
          }
        }

        Button {
          theme: menu.theme
          text: "Download"
          onClicked: menu.key(Commands.enter())
        }

        Button {
          theme: menu.theme
          text: "Cancel"
          onClicked: menu.key(Commands.escape())
        }
      }

      Text {
        textFormat: Text.PlainText
        x: menu.theme.px(8)
        width: parent.width - menu.theme.px(16)
        visible: text !== ""
        topPadding: menu.theme.px(10)
        wrapMode: Text.Wrap
        text: menu.note
        color: menu.theme.accentText
        font.family: menu.theme.fontFamily
        font.pixelSize: menu.theme.px(12)
      }
    }
  }
}
