import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root
  property color statusColor: Commons.Color.foreground
  property bool connected: false
  property bool connecting: false
  property bool information: false
  property string state: ''
  property real iconSize: Style.bar.iconCanvas
  implicitWidth: iconSize
  implicitHeight: iconSize

  readonly property string effectiveState: {
    var requested = String(state || '')
    if (['information', 'disconnected', 'connecting', 'connected'].indexOf(requested) >= 0)
      return requested
    if (information) return 'information'
    if (connecting) return 'connecting'
    if (connected) return 'connected'
    return 'disconnected'
  }
  // One plain mark for every state: the theme tint while connected, the given
  // status color otherwise, with no badge.
  readonly property string stateAsset: 'ic_vpn_status_information.webp'

  Image {
    id: androidStatusIcon
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    asynchronous: false
    cache: true
    source: Qt.resolvedUrl('../assets/status/' + root.stateAsset)
    sourceSize.width: Math.round(root.iconSize * Screen.devicePixelRatio)
    sourceSize.height: Math.round(root.iconSize * Screen.devicePixelRatio)
    mipmap: true
    // Kept as a hidden, smoothly scaled layer so the effect samples a live
    // texture; the bar scales icons after drawing them.
    visible: false
    layer.enabled: true
    layer.smooth: true
  }

  MultiEffect {
    id: tintedStatusIcon
    anchors.fill: androidStatusIcon
    source: androidStatusIcon
    colorization: 1.0
    colorizationColor: root.effectiveState === 'connected' ? ProtonUi.connectedColor : root.statusColor
  }

}
