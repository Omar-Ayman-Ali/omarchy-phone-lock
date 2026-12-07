pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import qs.Commons as Commons
import "Model.js" as Model

Item {
  id: root

  property var shell: null
  property var manifest: null

  // Persisted settings (avoid "enabled" on Item to prevent shadowing Item.enabled).
  property bool lockEnabled: false
  property string targetAddress: ""
  property string targetName: ""
  property int graceSeconds: 10
  property bool notifyOnCountdown: true
  property bool lockOnAdapterOff: false

  // Live state.
  property bool armed: false
  property bool countdownActive: false
  property int countdownRemaining: 0
  property bool configLoaded: false
  property var deviceRows: []
  property var targetDeviceRow: null
  property bool targetConnected: false
  property bool adapterPresent: false
  property bool adapterEnabled: false

  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property var bluetoothDevices: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string configPath: homeDir ? (homeDir + "/.local/state/omarchy/phone-lock.json") : ""

  readonly property string displayTargetName: {
    if (targetDeviceRow && targetDeviceRow.label) return targetDeviceRow.label
    if (targetName) return Model.sanitizeText(targetName, 64)
    return targetAddress
  }

  readonly property string statusKey: {
    if (!adapterPresent) return "no_adapter"
    if (countdownActive) return "countdown"
    if (targetAddress === "") return "no_device"
    if (!lockEnabled) return "off"
    if (!adapterEnabled) return "bluetooth_off"
    if (armed && targetConnected) return "armed"
    return "waiting"
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  FileView {
    id: configFile
    path: root.configPath
    blockLoading: true
    printErrors: false
  }

  Timer {
    id: saveTimer
    interval: 50
    repeat: false
    onTriggered: root.flushConfigSave()
  }

  Timer {
    id: watchTimer
    interval: 2000
    repeat: true
    running: root.lockEnabled && root.targetAddress !== "" && root.adapterPresent
    onTriggered: root.syncBluetoothState()
  }

  Timer {
    id: countdownTimer
    interval: 1000
    repeat: true
    running: false
    onTriggered: {
      if (!root.countdownActive) {
        stop()
        return
      }
      if (root.countdownRemaining <= 1) {
        stop()
        root.triggerLock()
        return
      }
      root.countdownRemaining = root.countdownRemaining - 1
    }
  }

  Process {
    id: lockCheckProcess
    command: ["omarchy-shell", "lock", "isLocked"]
    stdout: StdioCollector {
      id: lockCheckStdout
      waitForEnd: true
    }
    onExited: function(exitCode) {
      if (exitCode !== 0 || lockCheckStdout.text.trim() !== "true") {
        Quickshell.execDetached(["omarchy-system-lock"])
      }
    }
  }

  Connections {
    target: root.adapter
    function onEnabledChanged() { root.syncBluetoothState() }
    function onStateChanged() { root.syncBluetoothState() }
  }

  Instantiator {
    model: root.bluetoothDevices
    delegate: Connections {
      required property var modelData
      target: modelData
      function onConnectedChanged() { root.syncBluetoothState() }
      function onStateChanged() { root.syncBluetoothState() }
      function onPairedChanged() { root.syncBluetoothState() }
      function onBondedChanged() { root.syncBluetoothState() }
      function onTrustedChanged() { root.syncBluetoothState() }
      function onNameChanged() { root.syncBluetoothState() }
      function onDeviceNameChanged() { root.syncBluetoothState() }
      function onBatteryChanged() { root.syncBluetoothState() }
      function onBatteryAvailableChanged() { root.syncBluetoothState() }
    }
  }

  onAdapterChanged: syncBluetoothState()
  onBluetoothDevicesChanged: syncBluetoothState()

  Component.onCompleted: {
    if (root.configPath !== "") {
      loadInitialConfig(configFile.text())
    }
    configLoaded = true
    syncBluetoothState()
  }

  Component.onDestruction: {
    if (saveTimer.running) {
      saveTimer.stop()
      flushConfigSave()
    }
  }

  function loadInitialConfig(rawText) {
    const cfg = Model.parseConfig(rawText)
    root.lockEnabled = cfg.enabled
    root.targetAddress = cfg.targetAddress
    root.targetName = cfg.targetName
    root.graceSeconds = cfg.graceSeconds
    root.notifyOnCountdown = cfg.notifyOnCountdown
    root.lockOnAdapterOff = cfg.lockOnAdapterOff
  }

  function saveConfig() {
    if (root.configPath === "") return
    saveTimer.restart()
  }

  function flushConfigSave() {
    if (root.configPath === "") return
    const serialized = Model.serializeConfig({
      enabled: root.lockEnabled,
      targetAddress: root.targetAddress,
      targetName: root.targetName,
      graceSeconds: root.graceSeconds,
      notifyOnCountdown: root.notifyOnCountdown,
      lockOnAdapterOff: root.lockOnAdapterOff
    })
    configFile.setText(serialized)
  }

  function findRowByAddress(rows, address) {
    const target = Model.normalizeAddress(address)
    if (!target) return null
    for (let i = 0; i < rows.length; i++) {
      if (rows[i].address === target) return rows[i]
    }
    return null
  }

  function findLiveDevice(address) {
    const target = Model.normalizeAddress(address)
    if (!target) return null
    const devs = Model.toArray(root.bluetoothDevices)
    for (let i = 0; i < devs.length; i++) {
      const d = devs[i]
      if (d && Model.normalizeAddress(d.address) === target) return d
    }
    return null
  }

  function sendNotification(glyph, urgency, headline, body) {
    const safeHeadline = Model.sanitizeText(headline, 80)
    const safeBody = Model.sanitizeText(body, 160)
    if (!safeHeadline) return
    Quickshell.execDetached([
      "omarchy-notification-send",
      "--app-name", "Phone Lock",
      "-g", glyph,
      "-u", urgency,
      safeHeadline,
      safeBody
    ])
  }

  function startCountdown() {
    const secs = Model.clampGraceSeconds(root.graceSeconds)
    if (secs <= 0) {
      triggerLock()
      return
    }
    root.countdownRemaining = secs
    root.countdownActive = true
    countdownTimer.restart()

    if (root.notifyOnCountdown) {
      const label = root.displayTargetName || strings.t("fallback.phone")
      sendNotification(
        "\u{F033E}",
        "normal",
        strings.t("notify.disconnectHeadline"),
        strings.tn("notify.disconnectBody", secs)
          .arg(label)
          .arg(Commons.I18n.formatNumber(secs))
      )
    }
  }

  function stopCountdown(notifyReason) {
    const wasActive = root.countdownActive
    countdownTimer.stop()
    root.countdownActive = false
    root.countdownRemaining = 0

    if (wasActive && root.notifyOnCountdown && notifyReason) {
      if (notifyReason === "reconnected") {
        const label = root.displayTargetName || strings.t("fallback.phone")
        sendNotification(
          "\u{F094F}",
          "low",
          strings.t("notify.cancelledHeadline"),
          strings.t("notify.cancelledBodyReconnected").arg(label)
        )
      } else if (notifyReason === "manual") {
        sendNotification(
          "\u{F011C}",
          "low",
          strings.t("notify.cancelledHeadline"),
          strings.t("notify.cancelledBodyManual")
        )
      }
    }
  }

  function triggerLock() {
    countdownTimer.stop()
    root.countdownActive = false
    root.countdownRemaining = 0
    root.armed = false
    console.log("phone-lock: triggering screen lock for", root.targetAddress || "manual")
    if (!lockCheckProcess.running) {
      lockCheckProcess.running = true
    }
  }

  function syncBluetoothState() {
    const hasAdapter = !!root.adapter
    const adapterOn = hasAdapter && !!root.adapter.enabled
    root.adapterPresent = hasAdapter
    root.adapterEnabled = adapterOn

    const rows = adapterOn ? Model.deviceList(root.bluetoothDevices) : []
    if (!Model.deviceRowsEqual(root.deviceRows, rows)) {
      root.deviceRows = rows
    }

    let match = root.targetAddress !== "" ? findRowByAddress(rows, root.targetAddress) : null
    if (!match && root.targetAddress !== "") {
      // Fall back to scanning all known BlueZ devices if adapter is temporarily off.
      const liveDev = findLiveDevice(root.targetAddress)
      if (liveDev) match = Model.deviceRow(liveDev)
    }
    if (!Model.deviceRowEqual(root.targetDeviceRow, match)) {
      root.targetDeviceRow = match
    }
    root.targetConnected = !!(match && match.connected)

    if (match && match.label && match.label !== root.targetName) {
      root.targetName = match.label
      if (root.configLoaded) saveConfig()
    }

    const transition = Model.evaluateTransition(
      {
        enabled: root.lockEnabled,
        armed: root.armed,
        countdownActive: root.countdownActive,
        targetAddress: root.targetAddress,
        graceSeconds: root.graceSeconds,
        lockOnAdapterOff: root.lockOnAdapterOff
      },
      {
        adapterPresent: hasAdapter,
        adapterEnabled: adapterOn,
        deviceFound: !!match,
        deviceConnected: root.targetConnected
      }
    )

    const prevArmed = root.armed
    root.armed = transition.nextArmed
    if (!prevArmed && root.armed) {
      console.log("phone-lock: armed for", root.targetAddress)
    } else if (prevArmed && !root.armed && transition.action === "disarm") {
      console.log("phone-lock: disarmed for", root.targetAddress)
    }

    if (transition.action === "cancel_countdown") {
      console.log("phone-lock: countdown cancelled")
      stopCountdown(root.targetConnected ? "reconnected" : "")
    } else if (transition.action === "start_countdown") {
      console.log("phone-lock: countdown started", root.graceSeconds + "s")
      startCountdown()
    } else if (transition.action === "lock_now") {
      triggerLock()
    }
  }

  function setLockEnabled(value) {
    const next = !!value
    if (next === root.lockEnabled) return
    root.lockEnabled = next
    if (!next) {
      stopCountdown("")
      root.armed = false
    }
    saveConfig()
    syncBluetoothState()
  }

  function toggleEnabled() {
    setLockEnabled(!root.lockEnabled)
  }

  function selectDevice(address, name) {
    const normalized = Model.normalizeAddress(address)
    if (!normalized) return false
    const switching = normalized !== root.targetAddress
    if (switching) {
      stopCountdown("")
      root.armed = false
    }
    root.targetAddress = normalized
    let cleanName = Model.sanitizeText(name, 64)
    if (!cleanName) {
      const dev = findLiveDevice(normalized)
      cleanName = dev ? Model.deviceLabel(dev) : ""
    }
    root.targetName = cleanName || normalized
    // Selecting a phone from the picker enables protection if currently off.
    if (!root.lockEnabled) root.lockEnabled = true
    console.log("phone-lock: selected device", root.targetAddress, root.targetName)
    saveConfig()
    syncBluetoothState()
    return true
  }

  function clearDevice() {
    stopCountdown("")
    root.armed = false
    root.targetAddress = ""
    root.targetName = ""
    root.targetDeviceRow = null
    root.targetConnected = false
    saveConfig()
    syncBluetoothState()
  }

  function setGraceSeconds(seconds) {
    const clamped = Model.clampGraceSeconds(seconds)
    if (clamped === root.graceSeconds) return
    root.graceSeconds = clamped
    saveConfig()
    if (root.countdownActive) {
      if (clamped === 0) {
        triggerLock()
      } else if (root.countdownRemaining > clamped) {
        root.countdownRemaining = clamped
      }
    }
  }

  function setNotifyOnCountdown(value) {
    const next = !!value
    if (next === root.notifyOnCountdown) return
    root.notifyOnCountdown = next
    saveConfig()
  }

  function setLockOnAdapterOff(value) {
    const next = !!value
    if (next === root.lockOnAdapterOff) return
    root.lockOnAdapterOff = next
    saveConfig()
    syncBluetoothState()
  }

  function cancelCountdown() {
    if (!root.countdownActive) return false
    stopCountdown("manual")
    // Disarm until the phone reconnects so we do not immediately restart the timer.
    root.armed = false
    return true
  }

  function lockNow() {
    triggerLock()
  }

  function connectTarget() {
    const dev = findLiveDevice(root.targetAddress)
    if (!dev || !root.adapterEnabled) return false
    if (!dev.connected) dev.connect()
    return true
  }

  function statusJson() {
    return JSON.stringify({
      enabled: root.lockEnabled,
      armed: root.armed,
      status: root.statusKey,
      countdownActive: root.countdownActive,
      countdownRemaining: root.countdownRemaining,
      targetAddress: root.targetAddress,
      targetName: root.displayTargetName,
      targetConnected: root.targetConnected,
      graceSeconds: root.graceSeconds,
      notifyOnCountdown: root.notifyOnCountdown,
      lockOnAdapterOff: root.lockOnAdapterOff,
      adapterPresent: root.adapterPresent,
      adapterEnabled: root.adapterEnabled,
      deviceCount: root.deviceRows.length,
      devices: root.deviceRows
    })
  }

  Commons.ShellIpc {
    target: "io.github.omar-ayman-ali.phone-lock"

    function status(): string {
      return root.statusJson()
    }

    function enable(): string {
      root.setLockEnabled(true)
      return "ok"
    }

    function disable(): string {
      root.setLockEnabled(false)
      return "ok"
    }

    function toggle(): string {
      root.toggleEnabled()
      return root.lockEnabled ? "enabled" : "disabled"
    }

    function cancel(): string {
      return root.cancelCountdown() ? "ok" : "idle"
    }

    function lockNow(): string {
      root.lockNow()
      return "ok"
    }

    function selectDevice(address: string): string {
      return root.selectDevice(address, "") ? "ok" : "invalid"
    }

    function setGraceSeconds(seconds: int): string {
      root.setGraceSeconds(seconds)
      return "ok"
    }
  }
}
