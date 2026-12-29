# Wi-Fi popup for ML4W

A fast Wi-Fi dropdown for [ML4W OS](https://github.com/mylinuxforwork/dotfiles) on Hyprland. It runs inside ML4W's own Quickshell, so it opens quickly and follows your theme colors.

![The popup with example networks](screenshot.png)

- Networks appear while the scan is still running
- Join with a password, disconnect or forget a network
- Live internet latency, measured by pinging 1.1.1.1 only while the popup is open
- Switches for your NetworkManager VPNs, and for NetBird if it's installed

> **Made for ML4W 2.12.3 with Waybar.** On another ML4W version, bar or window manager you'll need to customize it. [AGENTS.md](AGENTS.md) lists what to change, for you or your AI agent.

## Install

```bash
git clone https://github.com/ayman2ppp2/ml4w-wifi-popup.git
cd ml4w-wifi-popup
./install.sh
```

You need ML4W with Quickshell, NetworkManager and FiraCode Nerd Font. `iw` (shows networks during a scan) and `nm-connection-editor` (the Network settings button) are optional.

### Or let your AI agent do it

Paste this into Claude Code, Codex or a similar agent:

> Install the Wi-Fi popup from https://github.com/ayman2ppp2/ml4w-wifi-popup on this computer. Follow its AGENTS.md and adapt it to my ML4W version and window manager.

## Open it

**Waybar:** click the network icon.

**ML4W's Quickshell bar** has no network icon, so add a shortcut to your keybindings in `~/.config/hypr/conf/keybindings/`:

```lua
hl.bind(mainMod .. " + ALT + N", hl.dsp.exec_cmd("qs ipc call wifi toggle"), { description = "Toggle the Wi-Fi popup" })
```

Pick another key if you already use that one.

## After an ML4W update

An update can replace `shell.qml`, which removes the popup. Run `./install.sh` again. Until then, the network icon does what it did before.

## What it changes

- Adds `~/.config/quickshell/WifiApp/`
- Adds two lines to `~/.config/quickshell/shell.qml`
- Replaces `~/.config/ml4w/settings/networkmanager.sh`, keeping your version beside it

`./uninstall.sh` undoes all of this.

## Limitations

- Networks that need a username (802.1X) or use WEP open in Network settings instead.
- Developed on ML4W 2.12.3. On 2.17.1, only the popup with that version's theme and the installer's file changes have been tested, not a full install.

## License

GPL-3.0, the same as ML4W.
