pragma Singleton
import QtQuick
import qs.Commons
import qs.Commons as Commons

// Local roles derived from Omarchy, never a separate plugin theme.
QtObject {
  property bool reducedMotion: false
  // Connected marks follow the theme, with a readable fallback on both light
  // and dark surfaces. An accent can differ from the text yet disappear into
  // the background, especially on a transparent bar.
  readonly property color connectedColor: connectedTint(Commons.Color.foreground,
    Commons.Color.popups.background, Commons.Color.accent)

  function connectedTint(foreground, background, accent) {
    var surface = blend(background, Commons.Color.background, background.a)
    if (distinct(accent, foreground) && contrast(accent, surface) >= 3) return accent
    var mint = Qt.rgba(95 / 255, 217 / 255, 154 / 255, 1)
    var green = Qt.rgba(24 / 255, 121 / 255, 78 / 255, 1)
    if (contrast(mint, surface) >= 3) return mint
    var black = Qt.rgba(0, 0, 0, 1)
    for (var amount = 1; amount > 0; amount -= 0.05) {
      var shade = blend(green, black, amount)
      if (contrast(shade, surface) >= 3) return shade
    }
    return black
  }

  function distinct(a, b) {
    var dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b
    return Math.sqrt(dr * dr + dg * dg + db * db) > 0.15
  }
  readonly property int transitionMs: reducedMotion ? 0 : 120
  readonly property int panelWidth: Style.space(420)
  readonly property int panelHeight: Style.space(640)
  readonly property int controlHeight: Math.max(40, Style.space(40))

  function linear(value) {
    return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4)
  }

  function luminance(color) {
    return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b)
  }

  function contrast(a, b) {
    var first = luminance(a), second = luminance(b)
    return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05)
  }

  function blend(foreground, background, amount) {
    return Qt.rgba(foreground.r * amount + background.r * (1 - amount),
                   foreground.g * amount + background.g * (1 - amount),
                   foreground.b * amount + background.b * (1 - amount), 1)
  }

  function secondaryText(foreground) {
    var background = blend(Commons.Color.popups.background, Commons.Color.background, Commons.Color.popups.background.a)
    var surfaces = [background]
    var fills = [Style.normalFillFor(foreground, Commons.Color.accent),
      Style.hoverFillFor(foreground, Commons.Color.accent), Style.focusFillFor(foreground, Commons.Color.accent),
      Style.selectedFillFor(foreground, Commons.Color.accent)]
    for (var i = 0; i < fills.length; ++i) surfaces.push(blend(fills[i], background, fills[i].a))
    function readable(color) {
      for (var i = 0; i < surfaces.length; ++i) if (contrast(color, surfaces[i]) < 4.5) return false
      return true
    }
    if (readable(Commons.Color.muted)) return Commons.Color.muted
    for (var amount = 0.65; amount < 1; amount += 0.05) {
      var candidate = blend(foreground, background, amount)
      if (readable(candidate)) return candidate
    }
    return foreground
  }
}
