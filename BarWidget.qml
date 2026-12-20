import QtQuick
import QtQuick.Effects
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
    if (agentState.tunnelOperationBusy) return 'connecting'
    if (!agentState.agentAvailable) return 'information'
    if (agentState.connected) return 'connected'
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
    pendingRoute = ''
    if (panelLoader.item) panelLoader.item.close()
  }

  function toggle() {
    if (opened || pendingOpen) close()
    else open()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item && !pendingOpen) panelLoader.item.closeForPopoutSwitch()
    else close()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  AgentState {
    id: agentState
  }

  ProtonStrings { id: strings; localeName: agentState.locale }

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
    asynchronous: true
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

  // Omarchy 4.0 only has qs ipc. Newer shells also dispatch over their own
  // socket and, from 4.6, select one handler when there are multiple bars.
  readonly property var ipcRegistry: typeof IpcRegistry === 'undefined' ? null : IpcRegistry
  IpcHandler {
    id: handler
    target: 'proton.omarchy'
    enabled: !root.ipcRegistry || typeof root.ipcRegistry.leads !== 'function' ||
      root.ipcRegistry.leads(handler, root.ipcRegistry.revision)
    Component.onCompleted: if (root.ipcRegistry) root.ipcRegistry.register(handler)
    Component.onDestruction: if (root.ipcRegistry) root.ipcRegistry.unregister(handler)

    function status(): string {
      if (agentState.cancelling) return 'cancelling'
      if (agentState.disconnecting) return 'disconnecting'
      if (agentState.connecting) return 'connecting'
      return agentState.agentAvailable ? agentState.status : 'unavailable'
    }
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
    tooltipText: agentState.cancelling ? strings.operationStage('tunnel.cancelling')
      : agentState.disconnecting ? strings.operationStage('tunnel.disconnecting')
      : agentState.connecting ? strings.text('connecting')
      : !agentState.agentAvailable ? strings.text('agent_unavailable')
      : agentState.connected ? strings.text('connection_protected') : strings.text('vpn_disconnected')
    // The bar shrinks a custom icon's drawn bounds to its 12px icon size, so
    // host an empty icon and draw the status mark at the bar's icon size.
    iconComponent: Component { Item {} }

    Item {
      id: statusMark
      readonly property real size: 'iconSize' in Style.bar ? Style.bar.iconSize : Style.bar.iconCanvas
      anchors.centerIn: parent
      width: size
      height: size

      Image {
        id: baseArt
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        source: root.statusIconState === 'connecting'
          ? Qt.resolvedUrl('assets/status/ic_vpn_status_connecting.webp')
          : Qt.resolvedUrl('assets/status/ic_vpn_status_information.webp')
        sourceSize.width: Math.round(statusMark.size * Screen.devicePixelRatio)
        sourceSize.height: Math.round(statusMark.size * Screen.devicePixelRatio)
        mipmap: true
        visible: false
        layer.enabled: true
        layer.smooth: true
      }

      MultiEffect {
        anchors.fill: parent
        source: baseArt
        colorization: 1.0
        colorizationColor: root.statusIconState === 'connected'
          ? ProtonUi.connectedTint(root.statusColor,
              root.bar ? root.bar.background : Commons.Color.bar.background,
              Commons.Color.accent) : root.statusColor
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
