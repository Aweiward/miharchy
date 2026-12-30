// For drive.sh: a MultiEffect must show in a capture. A white and a black half, blurred: the edge between them is gray.
(function() {
  return [
    [1000, function() {
      root.v = Qt.createQmlObject("import QtQuick; import QtQuick.Effects; Item { x: 100; y: 100; width: 200; height: 200; z: 99;"
        + " Row { id: halves; visible: false; layer.enabled: true; Rectangle { width: 100; height: 200; color: '#fff' } Rectangle { width: 100; height: 200; color: '#000' } }"
        + " MultiEffect { anchors.fill: parent; source: halves; autoPaddingEnabled: false; blurEnabled: true; blur: 1; blurMax: 32 } }", keyRoot)
    }],
    [600, function() { log("api", keyRoot.GraphicsInfo.api); grab("multieffect") }],
    [800, done]
  ]
})()
