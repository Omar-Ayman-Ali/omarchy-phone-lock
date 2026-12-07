# Phone Lock

An Omarchy shell plugin that automatically locks your screen when your paired Bluetooth phone disconnects (moves away from your PC).

## Features

- **Native BlueZ monitoring**: Runs inside `omarchy-shell` as a reactive `service` + `bar-widget` using `Quickshell.Bluetooth`, with zero timers when disabled/idle and a lightweight 2-second in-memory reconciliation check while actively guarding a selected phone.
- **Arm-on-connect safety**: Only arms once your selected phone is connected. Enabling the plugin while your phone is away—or unlocking the PC while the phone is still disconnected—will not trigger a lock loop.
- **Grace-period countdown**: Configurable delay (`0s`, `5s`, `10s`, `15s`, `30s`, `60s`) before locking, with a live bar countdown indicator, popup controls, and optional desktop notification so brief Bluetooth drops can recover or be cancelled.
- **Theme & bar aware**: Supports horizontal and vertical bars, `fixedEdge` alignment, `underFullscreen`, transparent bars, and all Omarchy themes and languages.
- **IPC control**: Exposes `omarchy-shell io.github.omar-ayman-ali.phone-lock ...` commands for keybindings or scripts.

## Dependencies

- Omarchy `4.5` / `4.6+` (`omarchy-shell`, `omarchy-system-lock`, `omarchy-notification-send`)
- BlueZ (`bluetooth.service`) with a working Bluetooth adapter and a paired phone

## Installation

### From a Git repository (Omarchy Plugin Manager)

```bash
omarchy plugin add https://github.com/Omar-Ayman-Ali/omarchy-phone-lock.git --enable
```

### Local install

1. Copy or clone this folder into `~/.config/omarchy/plugins/io.github.omar-ayman-ali.phone-lock/` (no symlinks inside the plugin folder).
2. Rescan and enable the plugin:

```bash
omarchy-shell shell rescanPlugins
omarchy plugin enable io.github.omar-ayman-ali.phone-lock
```

> Note: Because `keepLoaded: true` keeps the background service alive across plugin hot-reloads, restart the shell with `omarchy-restart-shell` after updating `Service.qml` on a running desktop.

## Usage

1. Pair and connect your phone via Omarchy's Bluetooth menu.
2. Left-click the **Phone Lock** icon on the bar to open the popup card.
3. Select your phone from **Paired Bluetooth devices** (this automatically turns auto-lock on).
4. Choose a **Lock delay** (`10s` by default, or `0s` for immediate lock).
5. When your phone disconnects while armed, the widget starts the countdown and locks the session via `omarchy-system-lock` when it reaches zero.
   - **Right-click** the bar icon during a countdown to cancel it (or right-click while idle to toggle auto-lock on/off).

### IPC Commands

```bash
omarchy-shell io.github.omar-ayman-ali.phone-lock status
omarchy-shell io.github.omar-ayman-ali.phone-lock enable
omarchy-shell io.github.omar-ayman-ali.phone-lock disable
omarchy-shell io.github.omar-ayman-ali.phone-lock toggle
omarchy-shell io.github.omar-ayman-ali.phone-lock cancel
omarchy-shell io.github.omar-ayman-ali.phone-lock lockNow
omarchy-shell io.github.omar-ayman-ali.phone-lock selectDevice "AA:BB:CC:DD:EE:FF"
omarchy-shell io.github.omar-ayman-ali.phone-lock setGraceSeconds 10
```

## Configuration

Settings are persisted locally at `~/.local/state/omarchy/phone-lock.json`.

## Removal

```bash
omarchy plugin disable io.github.omar-ayman-ali.phone-lock
rm -rf ~/.config/omarchy/plugins/io.github.omar-ayman-ali.phone-lock
rm -f ~/.local/state/omarchy/phone-lock.json
omarchy-shell shell rescanPlugins
```

## License

MIT — see [LICENSE](LICENSE).
