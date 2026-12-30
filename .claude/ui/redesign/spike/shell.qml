// Stage 0's throwaway test of the manga page's backdrop (SPEC.md, risk 1). $SPIKE picks what is drawn behind the hero:
//   none   the page without a backdrop, what the others are measured against
//   a      the cover decoded at 32x48 and scaled up smooth, no shader
//   b      MultiEffect on the cover at 160x240, baked once into a ShaderEffectSource
//   effect no backdrop, but a 16x16 MultiEffect elsewhere: what a process pays for its first effect
//   layer  a plain view-sized layer, to show that the memory reading sees one
// $SPIKE_COVERS: cover files, comma apart, shown 400 ms each; the last one stays. $SPIKE_OUT: the capture to write, if any.
import QtQuick
import QtQuick.Effects
import Quickshell

ShellRoot {
  FloatingWindow {
    id: window
    readonly property string kind: Quickshell.env("SPIKE")
    readonly property var covers: Quickshell.env("SPIKE_COVERS").split(",")
    readonly property color canvas: "#111216"
    property int shown: 0
    readonly property string cover: "file://" + covers[shown]
    implicitWidth: Number(Quickshell.env("SPIKE_WIDTH") || 1440)
    implicitHeight: Number(Quickshell.env("SPIKE_HEIGHT") || 900)
    color: canvas

    Timer {
      interval: 400
      running: window.shown < window.covers.length - 1
      repeat: true
      onTriggered: window.shown++
    }
    Timer {
      interval: 400 * window.covers.length + 800
      running: true
      onTriggered: {
        console.log("SPIKE ready", window.kind, page.width * window.devicePixelRatio, page.height * window.devicePixelRatio, page.GraphicsInfo.api)
        // A grab makes a view-sized texture of its own, so a memory run takes none.
        if (Quickshell.env("SPIKE_OUT")) page.grabToImage(function(r) { r.saveToFile(Quickshell.env("SPIKE_OUT")) })
      }
    }

    Item {
      id: page
      anchors.fill: parent
      layer.enabled: window.kind === "layer"

      Rectangle { anchors.fill: parent; color: window.canvas }

      // A few frames a second, as a page in use has: Qt frees the effect's buffers only while frames are drawn.
      Rectangle {
        id: tick
        width: 1
        height: 1
        Timer { interval: 100; running: true; repeat: true; onTriggered: tick.opacity = 1.5 - tick.opacity }
      }

      Loader {
        active: window.kind === "effect"
        sourceComponent: Item {
          Rectangle { id: dot; width: 16; height: 16; visible: false; layer.enabled: true; color: "#fff" }
          MultiEffect { width: 16; height: 16; source: dot; autoPaddingEnabled: false; blurEnabled: true; blur: 1; blurMax: 32 }
        }
      }

      Item {
        id: backdrop
        width: parent.width
        height: 420
        clip: true
        // The whole cover at the page's width; the slice that shows sits 22% down, as in the mockup.
        readonly property real coverHeight: width * 1.5
        readonly property real coverY: (height - coverHeight) * 0.22

        Image {
          visible: window.kind === "a"
          source: visible ? window.cover : ""
          sourceSize: Qt.size(32, 48)
          asynchronous: true
          smooth: true
          width: parent.width
          height: backdrop.coverHeight
          y: backdrop.coverY
          opacity: 0.47
        }

        Loader {
          active: window.kind === "b"
          sourceComponent: Item {
            // The effect lives for the frames that bake it: with the texture kept, its own buffers go.
            Item {
              id: rig
              width: 160
              height: 240
              Image {
                id: small
                anchors.fill: parent
                source: window.cover
                sourceSize: Qt.size(160, 240)
                asynchronous: true
                visible: false
                onStatusChanged: if (status === Image.Ready) effect.active = true
              }
              Loader {
                id: effect
                active: false
                anchors.fill: parent
                sourceComponent: MultiEffect {
                  source: small
                  autoPaddingEnabled: false
                  blurEnabled: true
                  blur: 1
                  blurMax: 32
                  saturation: 0.38
                }
                onLoaded: {
                  baked.bakes = 0
                  baked.scheduleUpdate()
                }
              }
            }
            ShaderEffectSource {
              id: baked
              sourceItem: rig
              hideSource: true
              live: false
              smooth: true
              textureSize: Qt.size(160, 240)
              width: backdrop.width
              height: backdrop.coverHeight
              y: backdrop.coverY
              opacity: 0.47
              // The effect has not drawn yet in the frame that bakes it first, so that texture is empty: bake twice.
              property int bakes: 0
              onScheduledUpdateCompleted: {
                bakes++
                if (bakes < 2) scheduleUpdate()
                else effect.active = false
              }
            }
          }
        }

        Rectangle {
          anchors.fill: parent
          visible: window.kind === "a" || window.kind === "b"
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(window.canvas, 0.52) }
            GradientStop { position: 0.45; color: Qt.alpha(window.canvas, 0.16) }
            GradientStop { position: 1; color: Qt.alpha(window.canvas, 0.58) }
          }
        }
        Rectangle {
          anchors.fill: parent
          visible: window.kind === "a" || window.kind === "b"
          gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(window.canvas, 0.25) }
            GradientStop { position: 0.62; color: Qt.alpha(window.canvas, 0.68) }
            GradientStop { position: 1; color: window.canvas }
          }
        }
      }

      Image {
        x: 32
        y: 72
        width: 212
        height: 318
        source: window.cover
        asynchronous: true
      }
      Column {
        x: 272
        y: 200
        spacing: 12
        Text { text: "A made-up title"; color: "#F4F4F6"; font.pixelSize: 32; font.bold: true }
        Text { text: "Author, artist"; color: "#A9ACB8"; font.pixelSize: 14 }
      }
      Column {
        x: 32
        y: 440
        spacing: 12
        Repeater {
          model: 18
          Text { required property int index; text: "Chapter " + (18 - index); color: "#F4F4F6"; font.pixelSize: 14 }
        }
      }
    }
  }
}
