import assert from "node:assert/strict"
import { createRequire } from "node:module"
import path from "node:path"
import { fileURLToPath } from "node:url"

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const require = createRequire(import.meta.url)
const Model = require(path.join(__dirname, "..", "Model.js"))

// 1. Address normalization
assert.equal(Model.normalizeAddress("aa:bb:cc:dd:ee:ff"), "AA:BB:CC:DD:EE:FF")
assert.equal(Model.normalizeAddress("11-22-33-44-55-66"), "11:22:33:44:55:66")
assert.equal(Model.normalizeAddress("aabbccddeeff"), "AA:BB:CC:DD:EE:FF")
assert.equal(Model.normalizeAddress("not-a-mac"), "")
assert.equal(Model.normalizeAddress(""), "")

// 2. Untrusted markup & control-char neutralization (tooltip / notification sinks)
const trackerName = '<img src="https://example.invalid/tracker">\nMy\t<b>Phone</b>\x00'
const safeName = Model.sanitizeText(trackerName, 64)
assert.equal(safeName.includes("<"), false)
assert.equal(safeName.includes(">"), false)
assert.equal(safeName.includes("&"), false)
assert.equal(/[\u0000-\u001f\u007f]/.test(safeName), false)
assert.match(safeName, /My/)

const longLabel = Model.sanitizeText("A".repeat(120), 20)
assert.equal(longLabel.length, 20)
assert.ok(longLabel.endsWith("…"))

// 3. Primitives-only device projection, deduplication & sorting (connected phones first)
const list = Model.deviceList([
  { address: "11:22:33:44:55:01", name: "Headphones", icon: "audio-headphones", connected: false, paired: true, batteryAvailable: false },
  { address: "11:22:33:44:55:02", name: '<script>alert(1)</script> Pixel', icon: "phone", connected: true, paired: true, batteryAvailable: true, battery: 0.84 },
  { address: "11-22-33-44-55-02", name: "Duplicate Pixel", icon: "phone", connected: true, paired: true, batteryAvailable: false },
  { address: "11:22:33:44:55:03", name: "Unknown Discovered", icon: "phone", connected: false, paired: false, bonded: false, trusted: false },
  { address: "11:22:33:44:55:04", name: "Galaxy S25", icon: "phone", connected: false, paired: true, batteryAvailable: false },
  { address: "4C:BB:6F:C4:5F:1D", name: "Infinix NOTE 50S 5G", icon: "", connected: false, paired: true, batteryAvailable: false }
])
assert.equal(list.length, 4)
assert.equal(list[0].address, "11:22:33:44:55:02")
assert.equal(list[0].isPhone, true)
assert.equal(list[0].batteryAvailable, true)
assert.equal(list[0].battery, 84)
assert.equal(list[0].label.includes("<"), false)
assert.equal(list[1].address, "11:22:33:44:55:04")
assert.equal(list[2].address, "4C:BB:6F:C4:5F:1D")
assert.equal(list[2].isPhone, true)
assert.equal(list[3].address, "11:22:33:44:55:01")
assert.equal(list[3].isPhone, false)

// 4. Row equality helpers (prevents PopupCard delegate churn on 2s reconciliation ticks)
const cloneList = list.map(function(row) { return { ...row } })
assert.equal(Model.deviceRowsEqual(list, cloneList), true)
cloneList[0].battery = 83
assert.equal(Model.deviceRowsEqual(list, cloneList), false)
assert.equal(Model.deviceRowEqual(null, null), true)
assert.equal(Model.deviceRowEqual(list[0], null), false)

// 5. Grace-seconds clamping
assert.equal(Model.clampGraceSeconds(-5), 0)
assert.equal(Model.clampGraceSeconds(0), 0)
assert.equal(Model.clampGraceSeconds(14.6), 15)
assert.equal(Model.clampGraceSeconds(999), 300)
assert.equal(Model.clampGraceSeconds(Number.NaN), 10)

// 6. Config parsing, serialization & corruption resilience
assert.deepEqual(Model.parseConfig("not json"), Model.DEFAULT_CONFIG)
assert.deepEqual(Model.parseConfig("[]"), Model.DEFAULT_CONFIG)
assert.deepEqual(Model.parseConfig("x".repeat(20000)), Model.DEFAULT_CONFIG)

const parsed = Model.parseConfig(JSON.stringify({
  enabled: true,
  targetAddress: "aa-bb-cc-dd-ee-ff",
  targetName: "<b>Phone</b>",
  graceSeconds: 999,
  notifyOnCountdown: false,
  lockOnAdapterOff: true
}))
assert.equal(parsed.enabled, true)
assert.equal(parsed.targetAddress, "AA:BB:CC:DD:EE:FF")
assert.equal(parsed.targetName.includes("<"), false)
assert.equal(parsed.graceSeconds, 300)
assert.equal(parsed.notifyOnCountdown, false)
assert.equal(parsed.lockOnAdapterOff, true)

const serialized = Model.serializeConfig({
  enabled: true,
  targetAddress: "aa-bb-cc-dd-ee-ff",
  targetName: "<b>Phone</b>",
  graceSeconds: -10,
  notifyOnCountdown: false,
  lockOnAdapterOff: true
})
assert.deepEqual(Model.parseConfig(serialized), {
  enabled: true,
  targetAddress: "AA:BB:CC:DD:EE:FF",
  targetName: "(b)Phone(/b)",
  graceSeconds: 0,
  notifyOnCountdown: false,
  lockOnAdapterOff: true
})

const clearedOnBadAddress = JSON.parse(Model.serializeConfig({
  enabled: true,
  targetAddress: "invalid-mac",
  targetName: "ShouldBeCleared",
  graceSeconds: 10
}))
assert.equal(clearedOnBadAddress.targetAddress, "")
assert.equal(clearedOnBadAddress.targetName, "")

// 7. State machine transitions
const basePrev = {
  enabled: true,
  armed: false,
  countdownActive: false,
  targetAddress: "AA:BB:CC:DD:EE:FF",
  graceSeconds: 10,
  lockOnAdapterOff: false
}

// Disconnected on startup -> stay disarmed, do not lock
assert.deepEqual(
  Model.evaluateTransition(basePrev, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: false }),
  { nextArmed: false, action: "none" }
)

// Phone connects -> arm
assert.deepEqual(
  Model.evaluateTransition(basePrev, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: true }),
  { nextArmed: true, action: "arm" }
)

// Already armed & connected -> stay armed with no-op (idempotent on 2s ticks)
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true }, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: true }),
  { nextArmed: true, action: "none" }
)

// Phone disconnects while armed -> start countdown
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true }, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: false }),
  { nextArmed: true, action: "start_countdown" }
)

// Disconnected while countdown already running -> keep counting, do not restart
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true, countdownActive: true }, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: false }),
  { nextArmed: true, action: "none" }
)

// Phone reconnects during countdown -> cancel countdown and stay armed
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true, countdownActive: true }, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: true }),
  { nextArmed: true, action: "cancel_countdown" }
)

// Instant lock (graceSeconds = 0) -> lock_now and disarm
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true, graceSeconds: 0 }, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: false }),
  { nextArmed: false, action: "lock_now" }
)

// Bluetooth turned off while lockOnAdapterOff = false -> disarm safely
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true, lockOnAdapterOff: false }, { adapterPresent: true, adapterEnabled: false, deviceFound: true, deviceConnected: false }),
  { nextArmed: false, action: "disarm" }
)

// Bluetooth turned off while lockOnAdapterOff = true -> start countdown
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true, lockOnAdapterOff: true }, { adapterPresent: true, adapterEnabled: false, deviceFound: true, deviceConnected: false }),
  { nextArmed: true, action: "start_countdown" }
)

// Bluetooth turned off while lockOnAdapterOff = true & countdown already running -> keep counting
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, armed: true, countdownActive: true, lockOnAdapterOff: true }, { adapterPresent: true, adapterEnabled: false, deviceFound: true, deviceConnected: false }),
  { nextArmed: true, action: "none" }
)

// Disabled -> cancel countdown and disarm
assert.deepEqual(
  Model.evaluateTransition({ ...basePrev, enabled: false, armed: true, countdownActive: true }, { adapterPresent: true, adapterEnabled: true, deviceFound: true, deviceConnected: false }),
  { nextArmed: false, action: "cancel_countdown" }
)

console.log("All Model.js unit tests passed.")
