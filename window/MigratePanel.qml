pragma ComponentBehavior: Bound

import QtQuick
import "Migrate.js" as Migrate
import "Model.js" as Model

// Migrate's dialogs, over the screen they came from: the options of one manga
// or of many, what the inspected manga is, and the confirms and the progress
// of a migration. view is the MigrateView, which has the state and runs the
// commands.
Item {
  id: root

  required property var view
  required property Theme theme
  readonly property string step: view.step
  readonly property var job: view.job
  readonly property var body: bodyLoader.item
  readonly property var keywordField: body && step === "bulk" ? body.field : null
  readonly property bool wide: ["options", "bulk", "inspect"].indexOf(step) !== -1

  // Moves the inspected manga's text.
  function scroll(rows) {
    flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + rows * theme.px(60)))
  }

  function reveal() {
    if (step !== "bulk" || !body) return
    const at = body.spanOf(view.cursor)
    if (at.y < flick.contentY) flick.contentY = at.y
    else if (at.y + at.height > flick.contentY + flick.height) flick.contentY = at.y + at.height - flick.height
  }

  component Label: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: root.theme.textSecondary
    font.family: root.theme.fontFamily
    font.pixelSize: root.theme.px(12)
  }

  component Caption: Label {
    color: root.theme.textMuted
    font.pixelSize: root.theme.px(11)
    font.weight: Font.DemiBold
    font.letterSpacing: 0.6
    font.capitalization: Font.AllUppercase
  }

  component Line: Rectangle {
    width: parent ? parent.width : 0
    height: 1
    color: root.theme.borderSubtle
  }

  component Act: Button {
    theme: root.theme
    height: theme.px(34)
    holdOff: root.view.settling
    showKey: true
    tipLayer: root.view
    onKey: root.view.press(command, undefined, true)
    onRun: root.view.press(command, undefined, true)
  }

  // An option: a check box before its label, or a switch after it.
  component Choice: Clickable {
    id: choice
    property bool on: false
    property bool switches: false
    property string text: ""
    property string detail: ""
    property string keyText: ""
    width: parent ? parent.width : 0
    height: words.height + theme.px(14)
    theme: root.theme
    hoverFill: theme.activeFill

    Rectangle {
      x: choice.theme.px(10)
      anchors.verticalCenter: parent.verticalCenter
      visible: !choice.switches
      width: choice.theme.px(16)
      height: width
      radius: choice.theme.px(4)
      color: choice.on ? choice.theme.accentFill : "transparent"
      border.width: choice.on ? 0 : 1
      border.color: choice.theme.textMuted

      Icon {
        anchors.centerIn: parent
        visible: choice.on
        name: "check"
        color: choice.theme.accentOn
        size: choice.theme.px(12)
      }
    }

    Column {
      id: words
      x: choice.theme.px(choice.switches ? 8 : 36)
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - x - choice.theme.px(56)
      spacing: choice.theme.px(3)

      Label {
        width: parent.width
        text: choice.text
        color: choice.theme.textPrimary
        font.pixelSize: choice.theme.px(13)
        font.weight: Font.Medium
      }

      Label {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        text: choice.detail
        color: choice.theme.textMuted
        font.pixelSize: choice.theme.px(11)
      }
    }

    Keycap {
      anchors.right: parent.right
      anchors.rightMargin: choice.theme.px(10)
      anchors.verticalCenter: parent.verticalCenter
      theme: choice.theme
      text: choice.keyText
    }

    // The row takes its clicks.
    Switch {
      anchors.right: parent.right
      anchors.rightMargin: choice.theme.px(8)
      anchors.verticalCenter: parent.verticalCenter
      visible: choice.switches
      enabled: false
      theme: choice.theme
      selected: choice.on
    }
  }

  // One of the two manga a migration is between.
  component Side: Item {
    id: side
    property string title: ""
    property string cover: ""
    property string coverFile: ""
    property string source: ""
    property string facts: ""
    property var gap: null
    height: root.theme.px(62)

    Cover {
      id: sideCover
      width: root.theme.px(42)
      height: parent.height
      theme: root.theme
      config: root.view.config
      source: side.cover
      file: side.coverFile
      title: side.title
      card: true
      color: root.theme.activeFill
      corner: root.theme.px(4)
      matte: root.theme.surface
    }

    Column {
      anchors.left: sideCover.right
      anchors.leftMargin: root.theme.px(10)
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: root.theme.px(4)

      Label {
        width: parent.width
        text: side.title
        color: root.theme.textPrimary
        font.pixelSize: root.theme.px(13)
        font.weight: Font.DemiBold
      }
      Label { width: parent.width; text: side.source }
      Row {
        spacing: root.theme.px(6)

        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: side.facts
          color: root.theme.textMuted
          font.pixelSize: root.theme.px(11)
        }
        Badge {
          readonly property color tone: side.gap && side.gap.tone === "more" ? root.theme.download : root.theme.bookmark
          theme: root.theme
          text: side.gap && side.gap.tone !== "same" ? side.gap.text : ""
          color: Qt.alpha(tone, 0.14)
          ink: tone
        }
      }
    }
  }

  Panel {
    id: box
    anchors.centerIn: parent
    width: Math.min(parent.width - root.view.pad * 2, root.theme.px(root.step === "options" ? 580 : root.wide ? 560 : 440))
    height: Math.min(parent.height - root.theme.px(32), root.theme.px(134) + bodyLoader.height)
    theme: root.theme
    tipLayer: root.view
    closeCommand: "migrate.back"
    onKey: root.view.press("migrate.back")
    onRun: root.view.press("migrate.back")
    title: ({
      options: root.job && root.job.target.inLibrary ? "Merge manga" : "Migrate manga",
      bulk: root.view.from ? "Source migration options" : "Migration options",
      inspect: root.view.inspected ? root.view.inspected.title : "Inspect",
      stop: "Stop migrating?",
      confirm: (root.view.replacing ? "Migrate " : "Copy ") + root.view.ready.length + " manga?",
      busy: root.view.replacing ? "Migrating" : "Copying"
    })[root.step] || ""
    subtitle: ({
      options: root.job ? "Select data to include" : "",
      bulk: root.view.manga.length + " manga" + (root.view.from ? " from " + root.view.from.name : "") + " · " + root.view.targets.length + (root.view.targets.length === 1 ? " target source" : " target sources"),
      busy: Math.min(root.view.doneCount + 1, root.view.totalCount) + " of " + root.view.totalCount
    })[root.step] || ""

    Line { x: -root.theme.px(16); width: parent.width + root.theme.px(32) }

    Flickable {
      id: flick
      // Room for the cursor's ring.
      readonly property int ring: root.theme.px(6)
      x: -ring
      y: root.theme.px(14)
      width: parent.width + ring * 2
      height: foot.y - y - root.theme.px(14)
      contentHeight: bodyLoader.height
      clip: contentHeight > height
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      Loader {
        id: bodyLoader
        x: flick.ring
        width: flick.width - x * 2
        sourceComponent: root.step === "options" ? (root.job ? optionsBody : noteBody) : root.step === "bulk" ? bulkBody : root.step === "inspect" ? (root.view.inspected ? inspectBody : noteBody) : root.step === "busy" ? busyBody : textBody
      }
    }

    Item {
      id: foot
      anchors.bottom: parent.bottom
      anchors.bottomMargin: -root.theme.px(4)
      width: parent.width
      height: root.theme.px(46)

      Line { x: -root.theme.px(16); width: parent.width + root.theme.px(32) }

      Act {
        anchors.bottom: parent.bottom
        restFill: "transparent"
        restBorder: theme.borderStrong
        showKey: command === "migrate.show"
        icon: command === "migrate.show" ? "external" : ""
        text: ({ options: root.job ? "Show target" : "Back", bulk: "Back", stop: "Keep going", confirm: "Back" })[root.step] || ""
        visible: text !== ""
        command: root.step === "options" && root.job ? "migrate.show" : "migrate.back"
      }

      Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: root.theme.px(8)

        Act {
          visible: root.step === "options" && root.job !== null
          text: "Copy"
          tip: "Migrate and keep the old manga"
          command: "migrate.copy"
        }

        Act {
          readonly property string says: ({
            options: !root.job ? "" : root.job.target.inLibrary ? "Merge" : "Migrate",
            bulk: "Start matching",
            stop: "Stop",
            confirm: root.view.replacing ? "Migrate" : "Copy"
          })[root.step] || ""
          visible: says !== ""
          text: says
          variant: root.step === "stop" ? "danger" : "primary"
          command: "migrate.open"
        }

        Act {
          visible: root.step === "busy" || root.step === "inspect"
          disabled: root.step === "busy" && root.view.stopped
          text: root.step === "busy" ? "Cancel" : "Back"
          command: "migrate.back"
        }
      }
    }
  }

  // What a step waits for, or why it cannot go on.
  Component {
    id: noteBody
    Label {
      wrapMode: Text.Wrap
      font.pixelSize: root.theme.px(13)
      text: root.step === "inspect" ? root.view.inspectNote : root.view.note
      color: root.step === "inspect" ? root.theme.textSecondary : root.view.noteFailed ? root.theme.urgent : root.theme.textSecondary
    }
  }

  Component {
    id: textBody
    Label {
      wrapMode: Text.Wrap
      lineHeight: 1.3
      font.pixelSize: root.theme.px(13)
      text: {
        const done = root.view.rows.filter(function(r) { return r.result && r.result.state !== "failed" }).length
        if (root.step === "stop") return "The matches found so far are forgotten." + (done ? " " + done + (done === 1 ? " manga is already done and stays so." : " manga are already done and stay so.") : " Your library has not changed.")
        const left = root.view.listed.length - root.view.ready.length - done
        return (root.view.replacing ? "Each old manga leaves the library once its data is on the new one." : "Each old manga stays in the library.")
          + "\nData: " + Migrate.flagText(root.view.prefs) + "."
          + (left ? "\n" + left + (left === 1 ? " manga has no match or is skipped, and does not change." : " manga have no match or are skipped, and do not change.") : "")
      }
    }
  }

  Component {
    id: busyBody
    Column {
      spacing: root.theme.px(12)

      Label {
        readonly property var row: Migrate.rowOf(root.view.rows, root.view.applyingId)
        width: parent.width
        font.pixelSize: root.theme.px(13)
        text: root.view.stopped ? "Stopping after this manga…" : row ? row.old.title + " → " + Migrate.nameParts(row.match.source.name).name : ""
      }

      Rectangle {
        width: parent.width
        height: root.theme.px(5)
        radius: height / 2
        color: root.theme.activeFill

        Rectangle {
          width: parent.width * root.view.doneCount / Math.max(1, root.view.totalCount)
          height: parent.height
          radius: height / 2
          color: root.theme.accent
        }
      }
    }
  }

  Component {
    id: optionsBody
    Column {
      id: options
      spacing: root.theme.px(2)
      readonly property var old: root.view.manga[0]
      readonly property var match: root.job.match

      Rectangle {
        width: parent.width
        height: root.theme.px(88)
        radius: root.theme.px(10)
        color: root.theme.surface
        border.width: 1
        border.color: root.theme.borderSubtle

        readonly property var gap: Migrate.delta(root.job.old.chapters.nodes.length, options.match.count)
        readonly property real half: (width - root.theme.px(28 + 44)) / 2

        Side {
          x: root.theme.px(14)
          y: root.theme.px(13)
          width: parent.half
          title: options.old.title
          cover: options.old.cover
          coverFile: options.old.coverFile
          source: Migrate.sourceText(options.old.sourceName)
          facts: {
            const last = Migrate.latestText(Migrate.newest(root.job.old.chapters.nodes))
            return root.job.old.chapters.nodes.length + " ch" + (last ? "  ·  " + last : "")
          }
        }

        Icon {
          anchors.centerIn: parent
          name: "migrate"
          size: root.theme.px(18)
          color: ({ more: root.theme.download, fewer: root.theme.bookmark })[parent.gap.tone] || root.theme.textMuted
        }

        Side {
          x: parent.width - width - root.theme.px(14)
          y: root.theme.px(13)
          width: parent.half
          title: options.match.title
          cover: Model.coverUrl(root.view.config, options.match.thumbnailUrl)
          source: Migrate.sourceText(options.match.source.name)
          facts: options.match.count + " ch"
          gap: parent.gap
        }
      }

      Caption {
        height: root.theme.px(40)
        verticalAlignment: Text.AlignVCenter
        text: "Data to include (remembered)"
      }

      Repeater {
        model: Migrate.dataRows(root.job, root.view.categories, root.view.manga[0].sourceName)

        Choice {
          required property var modelData
          on: Migrate.isOn(root.view.prefs, modelData.key)
          text: modelData.label
          detail: modelData.detail
          keyText: modelData.n
          command: "migrate.option" + modelData.n
          onKey: root.view.press(command)
          onRun: root.view.press(command)
        }
      }

      Item { width: 1; height: root.theme.px(8) }

      Rectangle {
        width: parent.width
        height: carries.height + root.theme.px(16)
        radius: root.theme.px(6)
        color: "transparent"
        border.width: 1
        border.color: root.theme.borderSubtle

        Label {
          id: carries
          x: root.theme.px(10)
          y: root.theme.px(8)
          width: parent.width - x * 2
          wrapMode: Text.Wrap
          font.pixelSize: root.theme.px(11)
          text: Migrate.carriesText(root.job)
        }
      }
    }
  }

  Component {
    id: bulkBody
    Column {
      id: bulk
      readonly property alias field: entry.field
      spacing: root.theme.px(8)

      // Where the option at index is, for the cursor.
      function spanOf(index) {
        const item = index < 4 ? chips : index === 4 ? downloads : index < 7 ? hides.itemAt(index - 5) : slows.itemAt(index - 7)
        return { y: item ? item.mapToItem(bulk, 0, 0).y : 0, height: item ? item.height : 0 }
      }

      Caption { text: "Data to migrate" }

      Flow {
        id: chips
        width: parent.width
        spacing: root.theme.px(8)

        Repeater {
          model: Migrate.FLAGS.slice(0, 4)

          Chip {
            required property var modelData
            required property int index
            theme: root.theme
            text: modelData.label
            selected: Migrate.isOn(root.view.prefs, modelData.key)
            cursor: root.view.cursor === index
            command: "migrate.toggle"
            onKey: root.view.press(command, index)
            onRun: root.view.press(command, index)
          }
        }
      }

      component Option: Choice {
        property int at: 0
        switches: true
        on: Migrate.isOn(root.view.prefs, Migrate.OPTIONS[at])
        restFill: root.view.cursor === at ? theme.activeFill : "transparent"
        restBorder: root.view.cursor === at ? theme.accent : "transparent"
        command: "migrate.toggle"
        onKey: root.view.press(command, at)
        onRun: root.view.press(command, at)
      }

      Option {
        id: downloads
        at: 4
        text: "Delete downloads of current manga after migration"
        detail: "Tracks, reading mode, and date added carry over automatically"
      }

      Line {}
      Caption { text: "Additional keywords (optional)" }

      WidgetPanel.Entry {
        id: entry
        width: parent.width
        theme: root.theme
        icon: ""
        typing: root.view.editing
        shown: root.view.keywords
        doneTip: "Keep the keywords"
        placeholder: "e.g. Official, Colored, Webtoon…"
        command: "migrate.search"
        tipLayer: root.view
        onOpened: root.view.press("migrate.search")
        onEmptied: if (root.view.live) root.view.keywords = ""
        onSent: function(event) { root.view.key(event) }
      }

      Label {
        color: root.theme.textMuted
        font.pixelSize: root.theme.px(11)
        text: "Appended to each title for this run only (not saved)."
      }

      Repeater {
        id: hides
        model: [
          { text: "Hide manga without a match", detail: "" },
          { text: "Hide manga without newer chapters", detail: "Only keep rows whose match has a higher latest chapter" }
        ]
        Option {
          required property var modelData
          required property int index
          at: 5 + index
          text: modelData.text
          detail: modelData.detail
        }
      }

      Line {}

      Rectangle {
        width: parent.width
        height: slowText.height + root.theme.px(18)
        radius: root.theme.px(8)
        color: Qt.alpha(root.theme.urgent, 0.14)
        border.width: 1
        border.color: Qt.alpha(root.theme.urgent, 0.4)

        Icon {
          x: root.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          name: "warning"
          color: root.theme.urgent
          size: root.theme.px(14)
        }

        Label {
          id: slowText
          x: root.theme.px(36)
          width: parent.width - x - root.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          wrapMode: Text.Wrap
          color: root.theme.urgent
          text: "These options are slower and send more requests, which may trigger rate limits or verification checks."
        }
      }

      Repeater {
        id: slows
        model: [
          { text: "Advanced search mode", detail: "Breaks down titles into keywords for wider matching" },
          { text: "Match based on chapter number", detail: "Searches all target sources and picks the match furthest ahead instead of first source priority" }
        ]
        Option {
          required property var modelData
          required property int index
          at: 7 + index
          text: modelData.text
          detail: modelData.detail
        }
      }

      Label {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        text: root.view.note
        color: root.view.noteFailed ? root.theme.urgent : root.theme.textSecondary
      }
    }
  }

  Component {
    id: inspectBody
    Column {
      id: inspect
      readonly property var manga: root.view.inspected
      spacing: root.theme.px(12)

      Row {
        width: parent.width
        spacing: root.theme.px(16)

        Cover {
          id: inspectCover
          width: root.theme.px(120)
          height: root.theme.px(176)
          theme: root.theme
          config: root.view.config
          source: Model.coverUrl(root.view.config, inspect.manga.thumbnailUrl)
          title: inspect.manga.title
          card: true
          matte: root.theme.elevated
        }

        Column {
          width: parent.width - inspectCover.width - parent.spacing
          spacing: root.theme.px(6)

          Repeater {
            model: [
              inspect.manga.by,
              [inspect.manga.status, inspect.manga.chapters.length + " chapters", Migrate.latestText(inspect.manga.latest)].filter(Boolean).join(" · "),
              inspect.manga.inLibrary ? "In your library" : "",
              inspect.manga.genre
            ].filter(Boolean)

            Label {
              required property string modelData
              width: parent.width
              wrapMode: Text.Wrap
              maximumLineCount: 2
              text: modelData
            }
          }

          Label {
            width: parent.width
            visible: text !== ""
            wrapMode: Text.Wrap
            maximumLineCount: 6
            color: root.theme.textPrimary
            text: inspect.manga.description
          }
        }
      }

      Caption { text: "Newest chapters" }

      Column {
        width: parent.width
        spacing: root.theme.px(8)

        Repeater {
          model: inspect.manga.chapters.slice(0, 30)

          Item {
            id: chapter
            required property var modelData
            width: parent.width
            height: root.theme.px(18)

            Label {
              width: parent.width - chapterDate.width - root.theme.px(12)
              text: [chapter.modelData.name, chapter.modelData.scanlator].filter(Boolean).join(" · ")
              color: chapter.modelData.read ? root.theme.textMuted : root.theme.textPrimary
            }
            Label {
              id: chapterDate
              anchors.right: parent.right
              color: root.theme.textMuted
              text: chapter.modelData.date
            }
          }
        }
      }
    }
  }
}
