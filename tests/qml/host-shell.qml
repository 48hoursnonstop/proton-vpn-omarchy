import QtQuick
import Quickshell
import qs.Commons
import qs.Ui as Ui

// Wayland import/lifecycle smoke check. The host remains closed throughout.
ShellRoot {
  id: suite
  property int suppressionCalls: 0
  property bool requestedSuppression: true
  Ui.PluginBarApi {
    id: barApi
    pluginId: 'proton.omarchy'
    moduleName: 'proton.omarchy'
  }
  ProtonPanel { id: host; bar: barApi }
  BarWidget { id: widget; bar: barApi }
  Component.onCompleted: {
    widget.open()
    widget.toggle()
    if (widget.pendingOpen || widget.opened) {
      widget.close()
      throw new Error('A second click must cancel the initial panel load')
    }
  }
  Timer {
    interval: 100
    running: true
    onTriggered: {
      if (typeof IpcRegistry !== 'undefined') {
        var status = IpcRegistry.call('proton.omarchy', 'status', [])
        if (!status.ran || status.output !== 'unavailable')
          throw new Error('The widget must register status without starting the agent')
      }
      host.setRoute('settings')
      // Omarchy 4.6 removed this facade callback. Install the probe only on
      // versions exposing it, and still exercise the real closed host on both.
      var supportsSuppression = '_setCenterHoverRevealSuppressed' in barApi
      if (supportsSuppression) barApi._setCenterHoverRevealSuppressed = function(value) {
        suite.suppressionCalls++
        suite.requestedSuppression = value
      }
      var previousCalls = suite.suppressionCalls
      // Exercise the real read-only facade without opening a desktop surface.
      host.openedChanged()
      if (supportsSuppression &&
          (suite.suppressionCalls !== previousCalls + 1 || suite.requestedSuppression))
        throw new Error('Host must use the bar facade setter when closing')
      console.log('HOST_QML', !widget.opened && !host.opened && host.route === 'settings')
      Qt.quit()
    }
  }
}
