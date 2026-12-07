pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "Model.js" as Model

Ui.PopupCard {
  id: popup

  required property var widget
  required property var catalog

  anchorItem: widget
  bar: widget.bar
  owner: widget
  open: widget.popupOpen
  contentWidth: popup.fittedContentWidth(Commons.Style.space(320))
  contentHeight: popup.fittedContentHeight(column.implicitHeight)

  component OptionRow: Row {
    id: optionRoot
    required property string label
    required property bool checked
    required property bool interactive
    signal toggled()

    width: parent.width
    spacing: Commons.Style.space(8)

    Text {
      textFormat: Text.PlainText
      text: optionRoot.label
      color: Commons.Color.popups.text
      font.family: Commons.Style.font.family
      font.pixelSize: Commons.Style.font.bodySmall
      elide: Text.ElideRight
      width: Math.max(0, parent.width - optionSwitch.implicitWidth - Commons.Style.space(8))
      anchors.verticalCenter: parent.verticalCenter
    }

    Ui.ToggleSwitch {
      id: optionSwitch
      anchors.verticalCenter: parent.verticalCenter
      checked: optionRoot.checked
      interactive: optionRoot.interactive
      foreground: Commons.Color.popups.text
      accent: Commons.Color.accent
      onToggled: optionRoot.toggled()
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Commons.Style.space(10)

    // Header row
    Row {
      width: parent.width
      spacing: Commons.Style.space(10)

      Text {
        textFormat: Text.PlainText
        text: popup.widget.barGlyph
        color: popup.widget.effectiveCountdownActive ? Commons.Color.urgent : Commons.Color.popups.text
        font.family: popup.widget.bar ? popup.widget.bar.fontFamily : Commons.Style.font.family
        font.pixelSize: Commons.Style.font.heading
        anchors.verticalCenter: parent.verticalCenter
      }

      Column {
        width: Math.max(0, parent.width - headerSwitch.implicitWidth - Commons.Style.space(38))
        spacing: Commons.Style.space(2)
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          text: popup.catalog.t("title")
          color: Commons.Color.popups.text
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.subtitle
          font.bold: true
          elide: Text.ElideRight
          width: parent.width
        }

        Text {
          textFormat: Text.PlainText
          text: popup.widget.statusSubtitle
          color: popup.widget.effectiveCountdownActive
            ? Commons.Color.urgent
            : Qt.darker(Commons.Color.popups.text, 1.35)
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.bodySmall
          elide: Text.ElideRight
          width: parent.width
        }
      }

      Ui.ToggleSwitch {
        id: headerSwitch
        anchors.verticalCenter: parent.verticalCenter
        checked: !!(popup.widget.service && popup.widget.service.lockEnabled)
        interactive: !!popup.widget.service
        foreground: Commons.Color.popups.text
        accent: Commons.Color.accent
        onToggled: if (popup.widget.service) popup.widget.service.toggleEnabled()
      }
    }

    // Active countdown alert card
    Ui.BorderSurface {
      visible: !!(popup.widget.service && popup.widget.service.countdownActive)
      width: parent.width
      height: countdownCol.implicitHeight + Commons.Style.space(16)
      radius: Commons.Style.spacing.md
      color: Commons.Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.urgent, Commons.Color.urgent)
      borderSpec: Commons.Border.controlSpec("normal", Commons.Color.popups.text, Commons.Color.urgent, Commons.Color.urgent)

      Column {
        id: countdownCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Commons.Style.space(8)
        spacing: Commons.Style.space(8)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          wrapMode: Text.WordWrap
          color: Commons.Color.popups.text
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.bodySmall
          font.bold: true
          text: {
            const secs = popup.widget.service ? Number(popup.widget.service.countdownRemaining || 0) : 0
            const name = popup.widget.targetLabel || popup.catalog.t("fallback.phone")
            return popup.catalog.tn("countdown.banner", secs)
              .arg(name)
              .arg(Commons.I18n.formatNumber(secs))
          }
        }

        Row {
          spacing: Commons.Style.space(8)

          Ui.Button {
            text: popup.catalog.t("action.cancel")
            iconText: "\u{F0156}"
            bordered: true
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            horizontalPadding: Commons.Style.spacing.controlPaddingX
            verticalPadding: Commons.Style.spacing.controlPaddingY
            onClicked: if (popup.widget.service) popup.widget.service.cancelCountdown()
          }

          Ui.Button {
            text: popup.catalog.t("action.lockNow")
            iconText: "\u{F033E}"
            bordered: true
            active: true
            foreground: Commons.Color.popups.text
            accent: Commons.Color.urgent
            horizontalPadding: Commons.Style.spacing.controlPaddingX
            verticalPadding: Commons.Style.spacing.controlPaddingY
            onClicked: {
              popup.widget.popupOpen = false
              if (popup.widget.service) popup.widget.service.lockNow()
            }
          }
        }
      }
    }

    // Prompt banner when enabled without a selected phone
    Ui.BorderSurface {
      visible: !!(popup.widget.service && popup.widget.service.lockEnabled && popup.widget.service.targetAddress === "")
      width: parent.width
      height: selectPromptText.implicitHeight + Commons.Style.space(12)
      radius: Commons.Style.spacing.md
      color: Commons.Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
      borderSpec: Commons.Border.controlSpec("normal", Commons.Color.popups.text, Commons.Color.accent)

      Text {
        id: selectPromptText
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Commons.Style.space(8)
        wrapMode: Text.WordWrap
        color: Commons.Color.popups.text
        font.family: Commons.Style.font.family
        font.pixelSize: Commons.Style.font.bodySmall
        text: popup.catalog.t("prompt.selectDevice")
      }
    }

    // Selected phone summary
    Ui.BorderSurface {
      visible: !!(popup.widget.service && popup.widget.service.targetAddress !== "")
      width: parent.width
      height: selectedCol.implicitHeight + Commons.Style.space(14)
      radius: Commons.Style.spacing.md
      color: Commons.Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
      borderSpec: Commons.Border.controlSpec("normal", Commons.Color.popups.text, Commons.Color.accent)

      Column {
        id: selectedCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Commons.Style.space(8)
        spacing: Commons.Style.space(6)

        Row {
          width: parent.width
          spacing: Commons.Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: popup.widget.service && popup.widget.service.targetConnected ? "\u{F094F}" : "\u{F0950}"
            color: popup.widget.service && popup.widget.service.targetConnected ? Commons.Color.accent : Qt.darker(Commons.Color.popups.text, 1.4)
            font.family: popup.widget.bar ? popup.widget.bar.fontFamily : Commons.Style.font.family
            font.pixelSize: Commons.Style.font.icon
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            width: Math.max(0, parent.width - Commons.Style.space(28))
            spacing: Commons.Style.space(1)
            anchors.verticalCenter: parent.verticalCenter

            Text {
              textFormat: Text.PlainText
              text: popup.widget.targetLabel
              color: Commons.Color.popups.text
              font.family: Commons.Style.font.family
              font.pixelSize: Commons.Style.font.body
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              textFormat: Text.PlainText
              color: Qt.darker(Commons.Color.popups.text, 1.35)
              font.family: Commons.Style.font.family
              font.pixelSize: Commons.Style.font.caption
              elide: Text.ElideRight
              width: parent.width
              text: {
                if (!popup.widget.service) return ""
                const conn = popup.widget.service.targetConnected
                  ? popup.catalog.t("device.connected")
                  : popup.catalog.t("device.disconnected")
                const row = popup.widget.service.targetDeviceRow
                if (row && row.batteryAvailable) {
                  return conn + " · " + popup.catalog.t("device.battery").arg(Commons.I18n.formatNumber(row.battery))
                }
                return conn
              }
            }

            Text {
              textFormat: Text.PlainText
              visible: !!(popup.widget.service && popup.widget.service.lockEnabled)
              color: popup.widget.service && popup.widget.service.armed && popup.widget.service.targetConnected
                ? Commons.Color.accent
                : Qt.darker(Commons.Color.popups.text, 1.35)
              font.family: Commons.Style.font.family
              font.pixelSize: Commons.Style.font.caption
              wrapMode: Text.WordWrap
              width: parent.width
              text: popup.widget.service && popup.widget.service.armed && popup.widget.service.targetConnected
                ? popup.catalog.t("device.armedHint")
                : popup.catalog.t("device.waitingHint")
            }
          }
        }

        Row {
          spacing: Commons.Style.space(6)

          Ui.Button {
            visible: !!(popup.widget.service && !popup.widget.service.targetConnected && popup.widget.service.adapterEnabled)
            text: popup.catalog.t("action.connect")
            iconText: "\u{F00B1}"
            bordered: true
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            fontSize: Commons.Style.font.bodySmall
            horizontalPadding: Commons.Style.space(8)
            verticalPadding: Commons.Style.space(4)
            onClicked: if (popup.widget.service) popup.widget.service.connectTarget()
          }

          Ui.Button {
            text: popup.catalog.t("action.lockNow")
            iconText: "\u{F033E}"
            bordered: true
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            fontSize: Commons.Style.font.bodySmall
            horizontalPadding: Commons.Style.space(8)
            verticalPadding: Commons.Style.space(4)
            onClicked: {
              popup.widget.popupOpen = false
              if (popup.widget.service) popup.widget.service.lockNow()
            }
          }

          Ui.Button {
            text: popup.catalog.t("action.clear")
            bordered: true
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            fontSize: Commons.Style.font.bodySmall
            horizontalPadding: Commons.Style.space(8)
            verticalPadding: Commons.Style.space(4)
            onClicked: if (popup.widget.service) popup.widget.service.clearDevice()
          }
        }
      }
    }

    Ui.PanelSeparator {
      foreground: Commons.Color.popups.text
    }

    Ui.PanelSectionHeader {
      text: popup.catalog.t("section.devices")
      foreground: Commons.Color.popups.text
    }

    Flickable {
      id: deviceScroll
      width: parent.width
      height: Math.min(deviceColumn.implicitHeight, Commons.Style.space(160))
      contentWidth: width
      contentHeight: deviceColumn.implicitHeight
      interactive: contentHeight > height
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      visible: !!(popup.widget.service && popup.widget.service.deviceRows && popup.widget.service.deviceRows.length > 0)

      Column {
        id: deviceColumn
        width: deviceScroll.width
        spacing: Commons.Style.space(4)

        Repeater {
          model: popup.widget.service ? popup.widget.service.deviceRows : []

          Ui.BorderSurface {
            id: deviceRowItem
            required property var modelData

            readonly property bool selected: !!(popup.widget.service && popup.widget.service.targetAddress === modelData.address)
            readonly property bool hovered: rowMouse.containsMouse

            width: deviceColumn.width
            height: rowInner.implicitHeight + Commons.Style.space(10)
            radius: Commons.Style.spacing.sm
            color: selected
              ? Commons.Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)
              : (hovered ? Commons.Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent) : "transparent")
            borderSpec: selected
              ? Commons.Border.controlSpec("normal", Commons.Color.popups.text, Commons.Color.accent)
              : Commons.Border.none()

            Row {
              id: rowInner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: deviceRowItem.borderLeft + Commons.Style.space(8)
              anchors.rightMargin: deviceRowItem.borderRight + Commons.Style.space(8)
              spacing: Commons.Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: deviceRowItem.modelData.isPhone ? "\u{F011C}" : "\u{F00AF}"
                color: deviceRowItem.modelData.connected ? Commons.Color.accent : Commons.Color.popups.text
                font.family: popup.widget.bar ? popup.widget.bar.fontFamily : Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                width: Commons.Style.space(16)
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter
              }

              Column {
                width: Math.max(0, parent.width - Commons.Style.space(44))
                spacing: Commons.Style.space(1)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                  textFormat: Text.PlainText
                  text: deviceRowItem.modelData.label
                  color: Commons.Color.popups.text
                  font.family: Commons.Style.font.family
                  font.pixelSize: Commons.Style.font.bodySmall
                  font.bold: deviceRowItem.selected
                  elide: Text.ElideRight
                  width: parent.width
                }

                Text {
                  textFormat: Text.PlainText
                  color: Qt.darker(Commons.Color.popups.text, 1.4)
                  font.family: Commons.Style.font.family
                  font.pixelSize: Commons.Style.font.caption
                  elide: Text.ElideRight
                  width: parent.width
                  text: {
                    const st = deviceRowItem.modelData.connected
                      ? popup.catalog.t("device.connected")
                      : popup.catalog.t("device.disconnected")
                    if (deviceRowItem.modelData.batteryAvailable) {
                      return st + " · " + popup.catalog.t("device.battery").arg(Commons.I18n.formatNumber(deviceRowItem.modelData.battery))
                    }
                    return st
                  }
                }
              }

              Text {
                textFormat: Text.PlainText
                visible: deviceRowItem.selected
                text: "\u{F012C}"
                color: Commons.Color.accent
                font.family: popup.widget.bar ? popup.widget.bar.fontFamily : Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                width: Commons.Style.space(16)
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              hoverEnabled: true
              preventStealing: true
              cursorShape: Qt.PointingHandCursor
              onClicked: if (popup.widget.service) popup.widget.service.selectDevice(deviceRowItem.modelData.address, deviceRowItem.modelData.label)
            }
          }
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      visible: !popup.widget.service || !popup.widget.service.deviceRows || popup.widget.service.deviceRows.length === 0
      width: parent.width
      wrapMode: Text.WordWrap
      color: Qt.darker(Commons.Color.popups.text, 1.35)
      font.family: Commons.Style.font.family
      font.pixelSize: Commons.Style.font.bodySmall
      text: popup.widget.service && !popup.widget.service.adapterEnabled
        ? popup.catalog.t("device.emptyBluetoothOff")
        : popup.catalog.t("device.empty")
    }

    Ui.PanelSeparator {
      foreground: Commons.Color.popups.text
    }

    Ui.PanelSectionHeader {
      text: popup.catalog.t("section.delay")
      foreground: Commons.Color.popups.text
    }

    Flow {
      width: parent.width
      spacing: Commons.Style.space(4)

      Repeater {
        model: Model.GRACE_PRESETS

        Ui.Button {
          required property int modelData
          text: modelData === 0
            ? popup.catalog.t("delay.instant")
            : popup.catalog.t("delay.seconds").arg(Commons.I18n.formatNumber(modelData))
          bordered: true
          selected: !!(popup.widget.service && popup.widget.service.graceSeconds === modelData)
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          fontSize: Commons.Style.font.caption
          horizontalPadding: Commons.Style.space(8)
          verticalPadding: Commons.Style.space(4)
          onClicked: if (popup.widget.service) popup.widget.service.setGraceSeconds(modelData)
        }
      }
    }

    Ui.PanelSeparator {
      foreground: Commons.Color.popups.text
    }

    Ui.PanelSectionHeader {
      text: popup.catalog.t("section.options")
      foreground: Commons.Color.popups.text
    }

    OptionRow {
      label: popup.catalog.t("option.notify")
      checked: !!(popup.widget.service && popup.widget.service.notifyOnCountdown)
      interactive: !!popup.widget.service
      onToggled: if (popup.widget.service) popup.widget.service.setNotifyOnCountdown(!popup.widget.service.notifyOnCountdown)
    }

    OptionRow {
      label: popup.catalog.t("option.lockOnAdapterOff")
      checked: !!(popup.widget.service && popup.widget.service.lockOnAdapterOff)
      interactive: !!popup.widget.service
      onToggled: if (popup.widget.service) popup.widget.service.setLockOnAdapterOff(!popup.widget.service.lockOnAdapterOff)
    }
  }
}
