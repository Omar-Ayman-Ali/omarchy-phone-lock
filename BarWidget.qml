pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "Model.js" as Model

Ui.BarWidget {
  id: root
  moduleName: "io.github.omar-ayman-ali.phone-lock"

  readonly property var service: root.bar && root.bar.shell && typeof root.bar.shell.serviceFor === "function"
    ? root.bar.shell.serviceFor(root.moduleName)
    : null

  readonly property color barForeground: root.bar ? root.bar.barForeground : Commons.Color.bar.text
  readonly property color barUrgent: root.bar ? root.bar.urgent : Commons.Color.urgent

  // Optional preview properties for `omarchy agent look plugin --set ...`
  property string previewStatus: ""
  property int previewCountdown: -1

  property bool popupOpen: false
  property real pulseOpacity: 1.0

  function close() {
    popupOpen = false
  }

  readonly property string effectiveStatus: {
    if (previewStatus !== "") return previewStatus
    if (!service) return "off"
    return service.statusKey || "off"
  }

  readonly property int effectiveCountdown: {
    if (previewCountdown >= 0) return previewCountdown
    return service ? Number(service.countdownRemaining || 0) : 0
  }

  readonly property bool effectiveCountdownActive: effectiveStatus === "countdown" && effectiveCountdown > 0

  readonly property bool iconDimmed: effectiveStatus === "off"
    || effectiveStatus === "no_device"
    || effectiveStatus === "no_adapter"
    || effectiveStatus === "bluetooth_off"
    || effectiveStatus === "waiting"

  readonly property string barGlyph: {
    if (effectiveCountdownActive) return "\u{F08EE}"
    if (effectiveStatus === "armed") return "\u{F094F}"
    if (effectiveStatus === "waiting" || effectiveStatus === "bluetooth_off") return "\u{F0950}"
    return "\u{F011C}"
  }

  readonly property string targetLabel: {
    if (!service) return ""
    return Model.sanitizeText(service.displayTargetName || service.targetAddress || "", 48)
  }

  readonly property string statusSubtitle: {
    if (!service) return strings.t("status.serviceUnavailable")
    if (effectiveStatus === "no_adapter") return strings.t("status.noAdapter")
    if (effectiveStatus === "no_device") return strings.t("status.noDevice")
    if (effectiveStatus === "off") return strings.t("status.off")
    if (effectiveStatus === "bluetooth_off") return strings.t("status.bluetoothOff")
    if (effectiveStatus === "countdown") return strings.t("status.countdown")
    if (effectiveStatus === "armed") return strings.t("status.armed")
    return strings.t("status.waiting")
  }

  readonly property string tooltipLabel: {
    const name = targetLabel || strings.t("fallback.phone")
    if (effectiveCountdownActive) {
      return Model.sanitizeText(
        strings.tn("tooltip.countdown", effectiveCountdown)
          .arg(name)
          .arg(Commons.I18n.formatNumber(effectiveCountdown)),
        140
      )
    }
    if (effectiveStatus === "no_adapter") return strings.t("tooltip.noAdapter")
    if (effectiveStatus === "no_device") return strings.t("tooltip.noDevice")
    if (effectiveStatus === "bluetooth_off") return strings.t("tooltip.bluetoothOff")
    if (effectiveStatus === "armed") return Model.sanitizeText(strings.t("tooltip.armed").arg(name), 140)
    if (effectiveStatus === "waiting") return Model.sanitizeText(strings.t("tooltip.waiting").arg(name), 140)
    if (targetLabel !== "") return Model.sanitizeText(strings.t("tooltip.offDevice").arg(targetLabel), 140)
    return strings.t("tooltip.off")
  }

  readonly property string countdownShortText: effectiveCountdownActive
    ? strings.tn("countdown.seconds", effectiveCountdown).arg(Commons.I18n.formatNumber(effectiveCountdown))
    : ""

  implicitWidth: root.vertical ? root.barSize : horizontalButton.implicitWidth
  implicitHeight: root.vertical ? verticalButton.implicitHeight : root.barSize

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  SequentialAnimation {
    id: countdownPulse
    loops: Animation.Infinite
    running: root.effectiveCountdownActive
      && root.visible
      && !!root.bar
      && !root.bar.barHidden
      && !root.underFullscreen
      && !root.bar.sessionLocked
      && !Commons.Style.reduceMotion
    onRunningChanged: {
      if (!running) root.pulseOpacity = 1.0
    }
    NumberAnimation {
      target: root
      property: "pulseOpacity"
      to: 0.55
      duration: Commons.Style.duration(450)
      easing.type: Easing.OutCubic
    }
    NumberAnimation {
      target: root
      property: "pulseOpacity"
      to: 1.0
      duration: Commons.Style.duration(450)
      easing.type: Easing.OutCubic
    }
  }

  function handleButtonPress(mouseButton) {
    if (mouseButton === Qt.RightButton) {
      if (root.service && root.service.countdownActive) {
        root.service.cancelCountdown()
      } else if (root.service && root.service.targetAddress !== "") {
        root.service.toggleEnabled()
      } else {
        root.popupOpen = !root.popupOpen
      }
      return
    }
    root.popupOpen = !root.popupOpen
  }

  Item {
    id: buttonHost
    anchors.fill: parent
    opacity: root.pulseOpacity

    Ui.BarIconButton {
      id: horizontalButton
      visible: !root.vertical
      anchors.verticalCenter: parent.verticalCenter
      x: root.fixedEdge === "start" ? 0
        : (root.fixedEdge === "end" ? Math.max(0, parent.width - width)
        : Math.round((parent.width - width) / 2))
      bar: root.bar
      text: root.barGlyph
      labelText: root.countdownShortText
      foreground: root.barForeground
      activeColor: root.barUrgent
      active: root.effectiveCountdownActive
      dimmed: root.iconDimmed
      tooltipText: root.tooltipLabel
      onPressed: function(mouseButton) { root.handleButtonPress(mouseButton) }
    }

    Ui.WidgetButton {
      id: verticalButton
      visible: root.vertical
      anchors.fill: parent
      bar: root.bar
      text: root.effectiveCountdownActive ? root.countdownShortText : root.barGlyph
      fontFamily: root.bar ? root.bar.fontFamily : Commons.Style.font.family
      fontSize: root.effectiveCountdownActive ? Commons.Style.font.caption : Commons.Style.bar.iconFont
      foreground: root.barForeground
      activeColor: root.barUrgent
      active: root.effectiveCountdownActive
      dimmed: root.iconDimmed
      tooltipText: root.tooltipLabel
      onPressed: function(mouseButton) { root.handleButtonPress(mouseButton) }
    }
  }

  Loader {
    id: popupLoader
    active: !!root.bar
    sourceComponent: Component {
      PopupContent {
        widget: root
        catalog: strings
      }
    }
  }
}
