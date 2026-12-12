import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import 'components'

ShellRoot {
  function check(ok, message) {
    if (!ok) throw new Error('STATUS COLOR: ' + message)
  }
  Timer {
    interval: 100
    running: true
    onTriggered: {
      var dark = Qt.rgba(0.08, 0.08, 0.1, 1)
      var light = Qt.rgba(1, 1, 1, 1)
      var blue = Qt.rgba(0.125, 0.369, 0.651, 1)
      var mint = Qt.rgba(95 / 255, 217 / 255, 154 / 255, 1)
      var lightFallback = ProtonUi.connectedTint(dark, light, dark)
      var darkFallback = ProtonUi.connectedTint(light, dark, light)
      check(ProtonUi.contrast(lightFallback, light) >= 3, 'fallback is readable on light bars')
      check(ProtonUi.contrast(darkFallback, dark) >= 3, 'fallback is readable on dark bars')
      check(ProtonUi.connectedTint(dark, light, blue) === blue, 'readable theme accent is preserved')
      check(ProtonUi.connectedTint(dark, light, mint) !== mint, 'faint accent cannot disappear on white')
      check(ProtonUi.connectedTint(light, dark, mint) === mint, 'the same accent is retained on a dark bar')
      for (var step = 0; step <= 20; ++step) {
        var background = Qt.rgba(step / 20, step / 20, step / 20, 1)
        check(ProtonUi.contrast(ProtonUi.connectedTint(dark, background, dark), background) >= 3,
          'fallback is readable on intermediate surface ' + step)
      }
      check(ProtonUi.contrast(ProtonUi.connectedColor,
        ProtonUi.blend(Commons.Color.popups.background, Commons.Color.background,
          Commons.Color.popups.background.a)) >= 3, 'panel tint is readable in the active theme')
      console.log('STATUS_COLOR_QML', true)
      Qt.quit()
    }
  }
}
