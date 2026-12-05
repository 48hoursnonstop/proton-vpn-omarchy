import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import 'components'

// Omarchy-native Proton VPN bar widget.
//
// The root follows Quattro's rich bar-widget contract: it is the popout
// identity, owns IPC, and lazily creates the panel only when requested.
BarWidget {
  id: root
  moduleName: 'proton.omarchy'

  property bool panelRequested: false
  property bool pendingOpen: false
  property string pendingRoute: ''
  Binding {
    target: ProtonUi
    property: 'reducedMotion'
    value: !!root.setting('reducedMotion', false)
  }

  // Bar chrome uses barForeground rather than the popup/content foreground.
  // Omarchy changes this value when transparent-bar contrast is active.
  readonly property color statusColor: bar ? bar.barForeground : Commons.Color.foreground
  readonly property string statusIconState: {
    if (agentState.connected) return 'connected'
    if (agentState.status === 'connecting' || agentState.tunnelOperationBusy) return 'connecting'
    if (agentState.status === 'disconnected' || agentState.status === 'error' ||
        agentState.accountStatus === 'signed_out' ||
        agentState.accountStatus === 'two_factor_required')
      return 'disconnected'
    return 'information'
  }

  readonly property bool opened: panelLoader.item
    ? panelLoader.item.opened === true
    : false

  readonly property bool popoutSwitchClosing: panelLoader.item
    ? panelLoader.item.popoutSwitchClosing === true
    : false

  readonly property real openPanelIndicatorWidth: Style.bar.iconSlot
  readonly property real openPanelIndicatorHeight: Math.max(Style.space(10), Math.round(Style.bar.iconSlot * 0.55))

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ('bar' in target) target.bar = root.bar
    if ('settings' in target) target.settings = root.settings
    if ('anchorItem' in target) target.anchorItem = button
    if ('hostWidget' in target) target.hostWidget = root
    if ('vpnState' in target) target.vpnState = agentState
    if ('installerState' in target) target.installerState = backendInstaller
    if ('uninstallerState' in target) target.uninstallerState = cleanUninstaller
  }

  ProtonStartup { vpnState: agentState }

  function open() {
    if (panelLoader.item) {
      panelLoader.item.open()
      return
    }
    pendingOpen = true
    panelRequested = true
  }

  function openRoute(route) {
    pendingRoute = String(route || 'home')
    if (panelLoader.item) {
      panelLoader.item.setRoute(pendingRoute)
      pendingRoute = ''
      panelLoader.item.open()
      return
    }
    pendingOpen = true
    panelRequested = true
  }

  function close() {
    pendingOpen = false
    if (panelLoader.item) panelLoader.item.close()
  }

  function toggle() {
    if (opened) close()
    else open()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
    else close()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  AgentState {
    id: agentState
  }

  BackendInstaller {
    id: backendInstaller
    vpnState: agentState
  }

  CleanUninstaller {
    id: cleanUninstaller
  }

  Connections {
    target: agentState
    function onActionRequested(action) {
      if (action === 'split-tunneling-settings') root.openRoute('split-tunneling')
      else if (action === 'login') root.openRoute('home')
    }
  }

  Loader {
    id: panelLoader
    active: root.panelRequested
    source: Qt.resolvedUrl('ProtonPanel.qml')
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(function() {
        root.injectPanel()
        if (root.pendingOpen && panelLoader.item) {
          root.pendingOpen = false
          if (root.pendingRoute) {
            panelLoader.item.setRoute(root.pendingRoute)
            root.pendingRoute = ''
          }
          panelLoader.item.open()
        }
      })
    }
  }

  IpcHandler {
    target: 'proton.omarchy'

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function home(): void { root.openRoute('home') }
    function recents(): void { root.openRoute('recents') }
    function locations(): void { root.openRoute('locations') }
    function gateways(): void { root.openRoute('gateways') }
    function profiles(): void { root.openRoute('profiles') }
    function details(): void { root.openRoute('details') }
    function settings(): void { root.openRoute('settings') }
    function splitTunneling(): void { root.openRoute('split-tunneling') }
    function support(): void { root.openRoute('support') }
    function about(): void { root.openRoute('about') }
    function defaultConnection(): void { root.openRoute('default-connection') }
    function account(): void { root.openRoute('account') }
    function diagnostics(): void { root.openRoute('diagnostics') }

    function connect(): void {
      if (backendInstaller.shouldShow) root.open()
      else agentState.quickConnect()
    }
    function disconnect(): void { agentState.disconnect() }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // The bar shrinks a custom icon's drawn bounds to its 12px icon size, so
    // host an empty icon to keep the button visible and draw the mark here:
    // the bare Proton triangle at the bar's icon size in every state, with a
    // small corner badge for the connection status.
    iconComponent: Component { Item {} }

    Item {
      id: statusMark
      readonly property real size: Style.bar.iconSize
      readonly property real badgeSize: Math.max(5, Math.round(size * 0.7))
      readonly property real badgeX: size - badgeSize * 0.5
      readonly property real badgeY: -badgeSize * 0.5
      readonly property bool badged: root.statusIconState !== 'information'
      readonly property string glyphPath: root.statusIconState === 'connected'
        ? 'M 2.8 5.2 L 4.4 6.8 L 7.3 3.6'
        : (root.statusIconState === 'disconnected'
          ? 'M 3.4 3.4 L 6.6 6.6 M 6.6 3.4 L 3.4 6.6' : '')
      anchors.centerIn: parent
      width: size
      height: size

      Image {
        id: baseArt
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        source: Qt.resolvedUrl('assets/status/ic_vpn_status_information.webp')
        sourceSize.width: Math.round(statusMark.size * Screen.devicePixelRatio)
        sourceSize.height: Math.round(statusMark.size * Screen.devicePixelRatio)
        mipmap: true
        visible: false
        layer.enabled: true
        layer.smooth: true
      }

      // A circle a little larger than the badge, cut out of the triangle so
      // the badge stays legible on any bar background.
      Item {
        id: badgeGap
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true
        Rectangle {
          readonly property real d: statusMark.badgeSize + 2
          x: statusMark.badgeX - 1
          y: statusMark.badgeY - 1
          width: d
          height: d
          radius: d / 2
          color: 'white'
        }
      }

      Item {
        anchors.fill: parent
        layer.enabled: statusMark.badged
        layer.smooth: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskInverted: true
          maskSource: badgeGap
        }

        MultiEffect {
          anchors.fill: parent
          source: baseArt
          colorization: 1.0
          colorizationColor: root.statusColor
        }
      }

      Rectangle {
        id: badge
        visible: statusMark.badged
        x: statusMark.badgeX
        y: statusMark.badgeY
        width: statusMark.badgeSize
        height: width
        radius: width / 2
        color: root.statusColor

        Shape {
          width: 10
          height: 10
          scale: badge.width / 10
          transformOrigin: Item.TopLeft
          visible: statusMark.glyphPath !== ''
          preferredRendererType: Shape.CurveRenderer
          ShapePath {
            strokeColor: Commons.Color.bar.background
            strokeWidth: 1.8
            fillColor: 'transparent'
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: statusMark.glyphPath }
          }
        }

        // Connecting: a plain badge that pulses.
        SequentialAnimation on opacity {
          running: root.statusIconState === 'connecting' && !ProtonUi.reducedMotion
          loops: Animation.Infinite
          onRunningChanged: if (!running) badge.opacity = 1
          NumberAnimation { to: 0.35; duration: 600; easing.type: Easing.InOutSine }
          NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
        }
      }
    }

    // Quattro-style mouse affordances:
    // left = panel, right = quick connect/disconnect, middle = connection details.
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) {
        if (backendInstaller.shouldShow) root.open()
        else agentState.toggleConnection()
      }
      else if (buttonCode === Qt.MiddleButton) root.openRoute('details')
      else root.toggle()
    }
  }
}
