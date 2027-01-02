pragma ComponentBehavior: Bound

import QtQuick
import "Migrate.js" as Migrate
import "Model.js" as Model

// Migrate's matches, one card per manga with its match beside it, and then
// what became of each. view is the MigrateView, which has the state and runs
// the commands.
Item {
  id: review

  required property var view
  required property Theme theme
  readonly property bool done: view.screen === "done"
  readonly property var tally: done ? Migrate.tally(view.listed) : ({ migrated: 0, merged: 0, copied: 0, skipped: 0, failed: 0 })
  readonly property int failed: tally.failed
  // Too narrow for the words on a card's buttons.
  readonly property bool tight: width < theme.px(860)

  function reveal() {
    const list = done ? outcomes : cards
    list.positionViewAtIndex(view.listCursor, ListView.Contain)
  }

  component Label: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: review.theme.textSecondary
    font.family: review.theme.fontFamily
    font.pixelSize: review.theme.px(12)
  }

  component Ring: Rectangle {
    anchors.fill: parent
    color: "transparent"
    radius: review.theme.px(10)
    border.width: 2
    border.color: review.view.live ? review.theme.accent : review.theme.cursorIdle
  }

  component Tone: Badge {
    property color tone: review.theme.textSecondary
    theme: review.theme
    color: Qt.alpha(tone, 0.14)
    ink: tone
  }

  // A button of the row at index, which takes the cursor there first.
  component Act: Button {
    property int row: -1
    theme: review.theme
    height: theme.px(30)
    tipLayer: review.view
    onKey: review.view.press(command, row)
    onRun: review.view.press(command, row)
  }

  component IconAct: IconButton {
    property int row: -1
    theme: review.theme
    width: theme.px(30)
    height: width
    hoverFill: theme.activeFill
    tipLayer: review.view
    onKey: review.view.press(command, row)
    onRun: review.view.press(command, row)
  }

  component Thumb: Cover {
    property string count: ""
    // What the cover lies on, whose color its corners take.
    property Rectangle on: null
    width: review.theme.px(56)
    height: review.theme.px(82)
    theme: review.theme
    config: review.view.config
    card: true
    corner: review.theme.px(6)
    color: review.theme.activeFill
    matte: on ? on.color : review.theme.surface

    Badge {
      x: review.theme.px(5)
      y: review.theme.px(5)
      z: 4
      theme: review.theme
      text: parent.count
      color: review.theme.canvas
      ink: review.theme.textPrimary
    }
  }

  Item {
    anchors.fill: parent
    visible: !review.done

    Row {
      id: filters
      height: review.theme.px(32)
      spacing: review.theme.px(12)

      Repeater {
        model: [{ id: "all", text: "All" }, { id: "matched", text: "Matched" }, { id: "attention", text: "Needs attention" }]

        Chip {
          required property var modelData
          theme: review.theme
          kind: "category"
          text: modelData.text
          count: Migrate.filtered(review.view.listed, modelData.id).length
          selected: review.view.filter === modelData.id
          onClicked: if (review.view.live) review.view.setFilter(modelData.id)
        }
      }
    }

    Row {
      anchors.right: parent.right
      anchors.verticalCenter: filters.verticalCenter
      spacing: review.theme.px(10)

      // What the two hide switches took off the list.
      Button {
        readonly property int count: review.view.showHidden ? 0 : review.view.rows.length - review.view.listed.length
        visible: count > 0 || review.view.showHidden
        anchors.verticalCenter: parent.verticalCenter
        theme: review.theme
        height: theme.px(28)
        text: count ? "Show " + count + " hidden" : "Hide again"
        showKey: true
        command: "migrate.hidden"
        onKey: review.view.press(command)
        onRun: review.view.press(command)
      }

      Label {
        visible: !review.view.settled && !review.tight
        anchors.verticalCenter: parent.verticalCenter
        color: review.theme.textMuted
        font.pixelSize: review.theme.px(11)
        text: "Searching 1 manga at a time…"
      }

      Rectangle {
        visible: !review.view.settled
        anchors.verticalCenter: parent.verticalCenter
        width: review.theme.px(180)
        height: review.theme.px(5)
        radius: height / 2
        color: review.theme.activeFill

        Rectangle {
          width: parent.width * (1 - Migrate.searchingCount(review.view.rows) / Math.max(1, review.view.rows.length))
          height: parent.height
          radius: height / 2
          color: review.theme.accent
        }
      }
    }

    ListView {
      id: cards
      anchors.fill: parent
      anchors.topMargin: review.theme.px(44)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      spacing: review.theme.px(8)
      model: RowModel { items: review.done ? [] : review.view.shown }

      delegate: Rectangle {
        id: pair
        required property var modelData
        required property int index
        readonly property var old: modelData.old
        readonly property var match: modelData.match
        readonly property var result: modelData.result
        readonly property bool applying: review.view.applyingId === modelData.id
        readonly property bool blocked: modelData.state === "blocked"
        readonly property bool free: !modelData.skipped && !applying && (!result || result.state === "failed")
        readonly property var gap: match ? Migrate.delta(old.total, match.count) : null
        readonly property real side: (width - review.theme.px(28 + 28 + 36) - actions.width) / 2.04
        width: cards.width
        height: review.theme.px(106)
        radius: review.theme.px(10)
        color: cardArea.containsMouse || index === review.view.listCursor ? review.theme.elevated : review.theme.surface
        border.width: 1
        border.color: blocked && !modelData.skipped ? Qt.alpha(review.theme.bookmark, 0.35) : review.theme.borderSubtle

        MouseArea {
          id: cardArea
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function(mouse) {
            if (!review.view.live) return
            review.view.point(pair.index)
            if (mouse.button !== Qt.RightButton || !pair.free) return
            const at = mapToItem(null, mouse.x, mouse.y)
            review.view.menu(pair.match ? "migrateRow" : "migrateUnmatched", pair.index, at.x, at.y)
          }
        }

        Item {
          anchors.fill: parent
          opacity: pair.modelData.skipped ? 0.4 : 1

          Thumb {
            id: oldCover
            on: pair
            x: review.theme.px(14)
            anchors.verticalCenter: parent.verticalCenter
            source: pair.old.cover
            file: pair.old.coverFile
            title: pair.old.title
            count: pair.old.total

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: review.view.pressCover(pair.index, pair.old.id)
            }
          }

          Column {
            id: oldText
            anchors.left: oldCover.right
            anchors.leftMargin: review.theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            width: pair.side - oldCover.width - review.theme.px(12)
            spacing: review.theme.px(4)

            Label {
              width: parent.width
              text: pair.old.title
              color: review.theme.textPrimary
              font.pixelSize: review.theme.px(14)
              font.weight: Font.DemiBold
            }
            Label { width: parent.width; text: Migrate.sourceText(pair.old.sourceName) }
            Label {
              width: parent.width
              color: review.theme.textMuted
              font.pixelSize: review.theme.px(11)
              text: Migrate.latestText(pair.old.latest) || pair.old.total + " chapters"
            }
          }

          Icon {
            x: review.theme.px(14) + pair.side + review.theme.px(18)
            anchors.verticalCenter: parent.verticalCenter
            name: "migrate"
            size: review.theme.px(18)
            color: pair.match ? ({ more: review.theme.download, fewer: review.theme.bookmark })[pair.gap.tone] || review.theme.textMuted
              : ["blocked", "failed", "none"].indexOf(pair.modelData.state) !== -1 ? review.theme.urgent : review.theme.textMuted
          }

          Item {
            x: review.theme.px(14 + 52) + pair.side
            width: pair.side * 1.04
            height: parent.height

            Thumb {
              id: newCover
              on: pair
              anchors.verticalCenter: parent.verticalCenter
              visible: pair.match !== null
              source: pair.match ? Model.coverUrl(review.view.config, pair.match.thumbnailUrl) : ""
              title: pair.match ? pair.match.title : ""
              count: pair.match ? pair.match.count : ""

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: review.view.pressCover(pair.index, pair.match.id)
              }
            }

            Rectangle {
              anchors.fill: newCover
              visible: !pair.match
              radius: review.theme.px(6)
              color: pair.blocked ? Qt.alpha(review.theme.bookmark, 0.14) : review.theme.canvas
              border.width: 1
              border.color: pair.blocked ? Qt.alpha(review.theme.bookmark, 0.35) : review.theme.borderSubtle

              Icon {
                anchors.centerIn: parent
                size: review.theme.px(24)
                color: pair.blocked ? review.theme.bookmark : pair.modelData.state === "failed" ? review.theme.urgent : review.theme.textMuted
                name: ({ blocked: "shield", failed: "warning", none: "close" })[pair.modelData.state] || "search"
              }
            }

            Column {
              anchors.left: newCover.right
              anchors.leftMargin: review.theme.px(12)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: review.theme.px(4)

              Label {
                width: parent.width
                color: pair.match ? review.theme.textPrimary : pair.blocked ? review.theme.bookmark : pair.modelData.state === "failed" ? review.theme.urgent : review.theme.textSecondary
                font.pixelSize: review.theme.px(14)
                font.weight: Font.DemiBold
                text: {
                  const r = pair.modelData
                  if (r.match) return r.match.title
                  const at = r.problems.length ? Migrate.nameParts(r.problems[0].source.name).name : ""
                  if (r.state === "searching") return r.id === review.view.verifyingId ? "Checking " + Migrate.nameParts(r.searching.name).name + "…" : r.searching ? "Searching " + Migrate.nameParts(r.searching.name).name + " (" + r.at + " of " + (r.retry || r.sources).length + ")…" : "Searching…"
                  return ({ blocked: "Needs human check on " + at, failed: at + " could not be searched", none: "No alternatives found" })[r.state] || "Waiting"
                }
              }

              Row {
                width: parent.width
                visible: pair.match !== null
                spacing: review.theme.px(6)

                Label {
                  id: matchSource
                  anchors.verticalCenter: parent.verticalCenter
                  width: Math.min(implicitWidth, parent.width - matchMore.width - matchMerge.width - review.theme.px(12))
                  text: pair.match ? Migrate.sourceText(pair.match.source.name) : ""
                }
                Tone { id: matchMore; text: pair.match && pair.match.more > 0 ? "+" + pair.match.more + " more" : "" }
                Tone { id: matchMerge; tone: review.theme.textPrimary; text: pair.match && pair.match.inLibrary ? "In library · merges" : "" }
              }

              Row {
                visible: pair.match !== null && !pair.result && !pair.applying
                spacing: review.theme.px(6)

                Label {
                  anchors.verticalCenter: parent.verticalCenter
                  color: review.theme.textMuted
                  font.pixelSize: review.theme.px(11)
                  text: pair.match ? Migrate.latestText(pair.match.latest) : ""
                }
                Label {
                  anchors.verticalCenter: parent.verticalCenter
                  visible: !!pair.gap && pair.gap.tone === "same"
                  color: review.theme.textMuted
                  font.pixelSize: review.theme.px(11)
                  text: pair.gap ? pair.gap.text : ""
                }
                Tone {
                  text: pair.gap && pair.gap.tone !== "same" ? pair.gap.text : ""
                  tone: pair.gap && pair.gap.tone === "more" ? review.theme.download : review.theme.bookmark
                }
              }

              Label {
                width: parent.width
                visible: text !== ""
                wrapMode: Text.Wrap
                maximumLineCount: 2
                color: pair.result && pair.result.state === "failed" ? review.theme.urgent : pair.result && pair.result.warning ? review.theme.bookmark : review.theme.textSecondary
                text: {
                  const r = pair.modelData
                  if (pair.applying) return review.view.replacing ? "Migrating…" : "Copying…"
                  if (r.result) return r.result.detail
                  if (r.match) return ""
                  const n = r.sources.length
                  if (r.state === "none") return "Searched " + n + (n === 1 ? " target source" : " target sources") + " · will be skipped"
                  if (r.state === "blocked") return "Skipped in background · verify once to unlock " + Migrate.nameParts(r.problems[0].source.name).name
                  if (r.state === "failed") return r.problems[0].reply.message || "The source did not answer"
                  if (r.id === review.view.verifyingId) return review.view.presenting ? "Finish the check in the verification window" : "A verification window may open"
                  return r.state === "searching" ? "Background search · won't open verification windows" : ""
                }
              }
            }
          }
        }

        Row {
          id: actions
          anchors.right: parent.right
          anchors.rightMargin: review.theme.px(14)
          anchors.verticalCenter: parent.verticalCenter
          width: review.theme.px(review.tight ? 150 : 230)
          layoutDirection: Qt.RightToLeft
          spacing: review.theme.px(6)

          Tone {
            anchors.verticalCenter: parent.verticalCenter
            readonly property var line: pair.result && pair.result.state !== "failed" ? Migrate.summary(pair.modelData) : null
            text: line ? line.badge : ""
            tone: line && line.warning ? review.theme.bookmark : review.theme.download
          }

          IconAct {
            row: pair.index
            visible: pair.free && pair.match !== null
            icon: "more"
            tip: "More"
            onClicked: {
              const at = mapToItem(null, 0, height)
              review.view.menu("migrateRow", pair.index, at.x, at.y)
            }
          }

          Act {
            row: pair.index
            visible: !pair.result && !pair.applying && (pair.modelData.skipped || pair.modelData.state === "waiting" || pair.modelData.state === "searching")
            restFill: "transparent"
            icon: pair.modelData.skipped ? "restart" : "close"
            text: pair.modelData.skipped ? "Take back" : "Skip"
            command: "migrate.skip"
          }

          IconAct {
            row: pair.index
            visible: pair.free && ["blocked", "failed", "none"].indexOf(pair.modelData.state) !== -1
            icon: "close"
            tip: "Skip"
            command: "migrate.skip"
          }

          IconAct {
            row: pair.index
            visible: pair.free && ["blocked", "failed", "none"].indexOf(pair.modelData.state) !== -1
            icon: "eye"
            tip: "Inspect"
            command: "migrate.inspect"
          }

          Act {
            row: pair.index
            visible: pair.free && pair.match !== null
            icon: "migrate"
            text: review.tight ? "" : "Migrate"
            tip: "Migrate this manga now"
            disabled: review.view.running
            command: "migrate.now"
          }

          Act {
            row: pair.index
            visible: pair.free && (pair.match !== null || pair.modelData.state === "none" || pair.modelData.state === "failed")
            restFill: pair.match ? "transparent" : theme.surface
            restBorder: theme.borderStrong
            icon: "search"
            text: review.tight ? "" : pair.match ? "Manual" : "Search manually"
            tip: "Choose the match yourself"
            command: "migrate.manual"
          }

          IconAct {
            row: pair.index
            visible: pair.free && pair.blocked
            icon: "search"
            tip: "Search manually"
            command: "migrate.manual"
          }

          Act {
            row: pair.index
            visible: pair.free && pair.blocked
            variant: "warn"
            icon: "shield"
            text: review.tight ? "" : "Verify & retry"
            tip: "Search this source once more, where it can show its check"
            disabled: review.view.verifyingId !== -1
            command: "migrate.verify"
          }
        }

        Ring { visible: pair.index === review.view.listCursor }
      }

      Label {
        anchors.centerIn: parent
        visible: cards.count === 0
        font.pixelSize: review.theme.px(13)
        text: review.view.rows.length > review.view.listed.length && !review.view.listed.length ? "Every manga is hidden by your options" : "No manga in this list"
      }
    }
  }

  Item {
    anchors.fill: parent
    visible: review.done

    Row {
      id: tiles
      width: parent.width
      spacing: review.theme.px(12)

      Repeater {
        model: [
          { count: review.tally.migrated + review.tally.copied, label: review.tally.copied && !review.tally.migrated ? "Copied" : review.tally.copied ? "Migrated or copied" : "Migrated", tone: "good" },
          { count: review.tally.merged, label: "Merged into library", tone: "good" },
          { count: review.tally.skipped, label: "Skipped", tone: "" },
          { count: review.tally.failed, label: "Failed (kept in library)", tone: "bad" }
        ]

        Rectangle {
          id: tile
          required property var modelData
          readonly property bool bad: modelData.tone === "bad" && modelData.count > 0
          width: (tiles.width - review.theme.px(36)) / 4
          height: review.theme.px(70)
          radius: review.theme.px(10)
          color: review.theme.surface
          border.width: 1
          border.color: bad ? Qt.alpha(review.theme.urgent, 0.4) : review.theme.borderSubtle

          Label {
            x: review.theme.px(16)
            y: review.theme.px(10)
            text: tile.modelData.count
            color: tile.bad ? review.theme.urgent : tile.modelData.tone === "good" && tile.modelData.count ? review.theme.download : review.theme.textSecondary
            font.pixelSize: review.theme.px(22)
            font.weight: Font.Bold
          }

          Label {
            x: review.theme.px(16)
            y: review.theme.px(40)
            width: parent.width - x * 2
            text: tile.modelData.label
          }
        }
      }
    }

    ListView {
      id: outcomes
      anchors.fill: parent
      anchors.topMargin: review.theme.px(84)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      spacing: review.theme.px(6)
      model: RowModel { items: review.done ? review.view.shown : [] }

      delegate: Rectangle {
        id: outcome
        required property var modelData
        required property int index
        readonly property var line: Migrate.summary(modelData)
        readonly property color tone: line.state === "failed" ? review.theme.urgent : line.state === "skipped" ? review.theme.textMuted : line.warning ? review.theme.bookmark : review.theme.download
        width: outcomes.width
        height: review.theme.px(66)
        radius: review.theme.px(10)
        color: outcomeArea.containsMouse || index === review.view.listCursor ? review.theme.elevated : review.theme.surface
        border.width: 1
        border.color: review.theme.borderSubtle

        MouseArea {
          id: outcomeArea
          anchors.fill: parent
          hoverEnabled: true
          onClicked: if (review.view.live) review.view.point(outcome.index)
        }

        Rectangle {
          id: dot
          x: review.theme.px(16)
          anchors.verticalCenter: parent.verticalCenter
          width: review.theme.px(26)
          height: width
          radius: width / 2
          color: Qt.alpha(outcome.tone, 0.16)

          Icon {
            anchors.centerIn: parent
            name: ({ failed: "close", skipped: "more" })[outcome.line.state] || (outcome.line.warning ? "warning" : "check")
            color: outcome.tone
            size: review.theme.px(14)
          }
        }

        Thumb {
          id: outcomeCover
          on: outcome
          anchors.left: dot.right
          anchors.leftMargin: review.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          width: review.theme.px(36)
          height: review.theme.px(52)
          corner: review.theme.px(4)
          source: outcome.modelData.old.cover
          file: outcome.modelData.old.coverFile
          title: outcome.modelData.old.title
        }

        Row {
          id: outcomeTop
          anchors.left: outcomeCover.right
          anchors.leftMargin: review.theme.px(12)
          y: review.theme.px(12)
          spacing: review.theme.px(8)

          Label {
            width: Math.min(implicitWidth, outcome.width * 0.35)
            text: outcome.modelData.old.title
            color: review.theme.textPrimary
            font.pixelSize: review.theme.px(14)
            font.weight: Font.DemiBold
          }

          Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: !review.tight
            color: review.theme.textMuted
            text: Migrate.nameParts(outcome.modelData.old.sourceName).name + (outcome.modelData.match ? " → " + Migrate.nameParts(outcome.modelData.match.source.name).name : "")
          }

          Tone { anchors.verticalCenter: parent.verticalCenter; text: outcome.line.badge; tone: outcome.tone }
        }

        Label {
          anchors.left: outcomeTop.left
          anchors.right: outcomeAct.left
          anchors.rightMargin: review.theme.px(12)
          y: review.theme.px(36)
          text: outcome.line.detail
          color: outcome.line.state === "failed" || outcome.line.warning ? outcome.tone : review.theme.textSecondary
        }

        Act {
          id: outcomeAct
          row: outcome.index
          anchors.right: parent.right
          anchors.rightMargin: review.theme.px(14)
          anchors.verticalCenter: parent.verticalCenter
          variant: outcome.line.action === "verify" ? "warn" : "secondary"
          text: ({ open: "Open manga", verify: "Verify & retry", retry: "Retry", manual: "Search manually" })[outcome.line.action]
          command: "migrate.open"
        }

        Ring { visible: outcome.index === review.view.listCursor }
      }
    }
  }
}
