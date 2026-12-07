var GRACE_PRESETS = [0, 5, 10, 15, 30, 60]

var DEFAULT_CONFIG = {
  enabled: false,
  targetAddress: "",
  targetName: "",
  graceSeconds: 10,
  notifyOnCountdown: true,
  lockOnAdapterOff: false
}

function normalizeAddress(value) {
  var raw = String(value || "").trim().toUpperCase()
  if (!raw) return ""
  var dashed = raw.replace(/-/g, ":")
  if (/^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(dashed)) return dashed
  var compact = raw.replace(/[^0-9A-F]/g, "")
  if (/^[0-9A-F]{12}$/.test(compact)) {
    return compact.match(/.{2}/g).join(":")
  }
  return ""
}

function sanitizeText(value, maxLen) {
  var limit = typeof maxLen === "number" && maxLen > 0 ? Math.floor(maxLen) : 64
  var text = String(value === undefined || value === null ? "" : value)
  text = text.replace(/[\u0000-\u001f\u007f]/g, " ")
  // Neutralize markup characters so untrusted BlueZ device names cannot be
  // promoted to rich text in tooltips, notifications, or Text items.
  text = text.replace(/[<>&]/g, function(ch) {
    if (ch === "<") return "("
    if (ch === ">") return ")"
    return "+"
  })
  text = text.replace(/\s+/g, " ").trim()
  if (text.length > limit) {
    text = text.slice(0, Math.max(1, limit - 1)).trimEnd() + "…"
  }
  return text
}

function toArray(values) {
  if (!values) return []
  if (Array.isArray(values)) return values.slice()
  var length = Number(values.length || 0)
  if (!isFinite(length) || length <= 0) return []
  var list = []
  for (var i = 0; i < length; i++) list.push(values[i])
  return list
}

function deviceLabel(device) {
  if (!device) return ""
  return sanitizeText(device.name || device.deviceName || device.address || "", 64)
}

function isPhoneDevice(device) {
  if (!device) return false
  var icon = String(device.icon || "").toLowerCase()
  if (icon === "phone" || icon.indexOf("cellphone") !== -1 || icon.indexOf("smartphone") !== -1 || icon.indexOf("handset") !== -1) return true
  if (icon.indexOf("headphone") !== -1 || icon.indexOf("headset") !== -1 || icon.indexOf("audio") !== -1 || icon.indexOf("keyboard") !== -1 || icon.indexOf("mouse") !== -1) return false
  var label = deviceLabel(device).toLowerCase()
  return /\b(iphone|pixel|galaxy|oneplus|xiaomi|android|infinix|redmi|poco|oppo|vivo|realme|moto|huawei|honor|xperia|nothing|phone|5g|note)\b/.test(label)
}

function deviceRow(device) {
  if (!device) return null
  var address = normalizeAddress(device.address)
  if (!address) return null
  var label = deviceLabel(device) || address
  var batteryAvailable = !!device.batteryAvailable
  var rawBattery = Number(device.battery)
  // Quickshell's BluetoothDevice.battery reports 0.0-1.0; normalize to 0-100.
  var battery = batteryAvailable && isFinite(rawBattery)
    ? Math.max(0, Math.min(100, Math.round(rawBattery <= 1 ? rawBattery * 100 : rawBattery)))
    : -1
  return {
    address: address,
    label: label,
    icon: sanitizeText(device.icon || "", 40),
    isPhone: isPhoneDevice(device),
    connected: !!device.connected,
    paired: !!device.paired,
    bonded: !!device.bonded,
    trusted: !!device.trusted,
    batteryAvailable: batteryAvailable && battery >= 0,
    battery: battery
  }
}

function deviceList(devices) {
  var values = toArray(devices)
  var rows = []
  var seen = ({})
  for (var i = 0; i < values.length; i++) {
    var d = values[i]
    if (!d) continue
    if (!(d.connected || d.paired || d.bonded || d.trusted)) continue
    var row = deviceRow(d)
    if (!row || seen[row.address]) continue
    seen[row.address] = true
    rows.push(row)
  }

  rows.sort(function(a, b) {
    if (a.connected !== b.connected) return a.connected ? -1 : 1
    if (a.isPhone !== b.isPhone) return a.isPhone ? -1 : 1
    return a.label.localeCompare(b.label)
  })
  return rows
}

function deviceRowEqual(a, b) {
  if (a === b) return true
  if (!a || !b) return false
  return a.address === b.address
    && a.label === b.label
    && a.icon === b.icon
    && a.isPhone === b.isPhone
    && a.connected === b.connected
    && a.paired === b.paired
    && a.bonded === b.bonded
    && a.trusted === b.trusted
    && a.batteryAvailable === b.batteryAvailable
    && a.battery === b.battery
}

function deviceRowsEqual(prevRows, nextRows) {
  if (prevRows === nextRows) return true
  if (!Array.isArray(prevRows) || !Array.isArray(nextRows)) return false
  if (prevRows.length !== nextRows.length) return false
  for (var i = 0; i < prevRows.length; i++) {
    if (!deviceRowEqual(prevRows[i], nextRows[i])) return false
  }
  return true
}

function clampGraceSeconds(value) {
  var num = Number(value)
  if (!isFinite(num)) return DEFAULT_CONFIG.graceSeconds
  var rounded = Math.round(num)
  if (rounded < 0) return 0
  if (rounded > 300) return 300
  return rounded
}

function parseConfig(rawText) {
  var base = {
    enabled: DEFAULT_CONFIG.enabled,
    targetAddress: DEFAULT_CONFIG.targetAddress,
    targetName: DEFAULT_CONFIG.targetName,
    graceSeconds: DEFAULT_CONFIG.graceSeconds,
    notifyOnCountdown: DEFAULT_CONFIG.notifyOnCountdown,
    lockOnAdapterOff: DEFAULT_CONFIG.lockOnAdapterOff
  }
  var text = String(rawText || "").trim()
  if (!text || text.length > 16384) return base

  var parsed
  try {
    parsed = JSON.parse(text)
  } catch (e) {
    return base
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return base

  var addr = normalizeAddress(parsed.targetAddress)
  return {
    enabled: parsed.enabled === true,
    targetAddress: addr,
    targetName: addr ? sanitizeText(parsed.targetName, 64) : "",
    graceSeconds: clampGraceSeconds(parsed.graceSeconds),
    notifyOnCountdown: parsed.notifyOnCountdown !== false,
    lockOnAdapterOff: parsed.lockOnAdapterOff === true
  }
}

function serializeConfig(cfg) {
  var addr = normalizeAddress(cfg && cfg.targetAddress)
  var normalized = {
    enabled: !!(cfg && cfg.enabled),
    targetAddress: addr,
    targetName: addr ? sanitizeText(cfg.targetName, 64) : "",
    graceSeconds: clampGraceSeconds(cfg ? cfg.graceSeconds : DEFAULT_CONFIG.graceSeconds),
    notifyOnCountdown: cfg ? cfg.notifyOnCountdown !== false : true,
    lockOnAdapterOff: !!(cfg && cfg.lockOnAdapterOff)
  }
  return JSON.stringify(normalized, null, 2) + "\n"
}

function evaluateTransition(prev, snapshot) {
  var state = prev || {}
  var snap = snapshot || {}

  var enabled = !!state.enabled
  var armed = !!state.armed
  var countdownActive = !!state.countdownActive
  var targetAddress = normalizeAddress(state.targetAddress)
  var graceSeconds = clampGraceSeconds(state.graceSeconds)
  var lockOnAdapterOff = !!state.lockOnAdapterOff

  var adapterPresent = !!snap.adapterPresent
  var adapterEnabled = !!snap.adapterEnabled
  var deviceFound = !!snap.deviceFound
  var deviceConnected = !!snap.deviceConnected

  if (!enabled || !targetAddress) {
    return {
      nextArmed: false,
      action: countdownActive ? "cancel_countdown" : "none"
    }
  }

  if (adapterPresent && adapterEnabled && deviceFound && deviceConnected) {
    return {
      nextArmed: true,
      action: countdownActive ? "cancel_countdown" : (armed ? "none" : "arm")
    }
  }

  if (!adapterPresent || !adapterEnabled) {
    if (lockOnAdapterOff && armed) {
      if (countdownActive) return { nextArmed: true, action: "none" }
      if (graceSeconds <= 0) return { nextArmed: false, action: "lock_now" }
      return { nextArmed: true, action: "start_countdown" }
    }
    return {
      nextArmed: false,
      action: countdownActive ? "cancel_countdown" : (armed ? "disarm" : "none")
    }
  }

  // Adapter is present & enabled, and the target device is disconnected.
  if (!armed) {
    return {
      nextArmed: false,
      action: countdownActive ? "cancel_countdown" : "none"
    }
  }

  if (countdownActive) {
    return { nextArmed: true, action: "none" }
  }

  if (graceSeconds <= 0) {
    return { nextArmed: false, action: "lock_now" }
  }

  return { nextArmed: true, action: "start_countdown" }
}

if (typeof module !== "undefined") {
  module.exports = {
    GRACE_PRESETS: GRACE_PRESETS,
    DEFAULT_CONFIG: DEFAULT_CONFIG,
    normalizeAddress: normalizeAddress,
    sanitizeText: sanitizeText,
    toArray: toArray,
    deviceLabel: deviceLabel,
    isPhoneDevice: isPhoneDevice,
    deviceRow: deviceRow,
    deviceList: deviceList,
    deviceRowEqual: deviceRowEqual,
    deviceRowsEqual: deviceRowsEqual,
    clampGraceSeconds: clampGraceSeconds,
    parseConfig: parseConfig,
    serializeConfig: serializeConfig,
    evaluateTransition: evaluateTransition
  }
}
