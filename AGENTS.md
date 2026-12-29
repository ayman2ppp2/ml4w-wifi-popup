# Instructions for AI agents

This repo adds a Wi-Fi popup to ML4W OS (Hyprland dotfiles). If your user gave you this link, they most likely want it installed. Read `install.sh` before running it.

## Install

1. Check that this is ML4W with Quickshell. Both files must exist: `~/.config/quickshell/shell.qml` and `~/.config/quickshell/CustomTheme/Theme.qml`. If not, stop and tell the user; this repo doesn't support other setups.
2. Clone the repo and run `./install.sh` as the user, not with sudo. It changes nothing if a requirement is missing, and is safe to run again.
3. If it notes that `iw` or `nm-connection-editor` is missing, offer to install the package. Both are optional.
4. Run `cat ~/.config/ml4w/settings/statusbar` to see which bar is used:
   - `waybar`: the network icon already opens the popup.
   - `quickshell`: this bar has no network icon. Offer to add the shortcut from the README. First check that the key is free in `~/.config/hypr/conf/keybindings/`, and edit the file that `~/.config/hypr/conf/keybinding.lua` loads.

## Verify

```bash
qs ipc call wifi open
sleep 2
qs ipc call wifi status   # JSON; "networks" should be above 0 when Wi-Fi is on
qs ipc call wifi close
```

`qs` exits 0 even when a call fails, so check the output, not the exit code.

## If the popup isn't there

- `qs log` shows why the shell failed to load.
- If the files are in place but `qs ipc call wifi isOpen` doesn't answer `true` or `false`, the running shell hasn't reloaded. Ask the user to log out and back in.
- Don't start `qs` from your own terminal session. It also runs ML4W's sidebar and wallpaper picker, and they all close when your session ends.
- After an ML4W update, run `./install.sh` again.

## Be careful

- Don't connect to, disconnect from or forget networks, or switch VPNs, to test this. You could cut off the user's connection, and your own.
- Don't ask for Wi-Fi passwords. The user types them into the popup.

## Remove

Run `./uninstall.sh`. Also remove the shortcut if you added one.

## Changing the code

Everything is in `WifiApp/WifiWindow.qml`. Colors and fonts come from ML4W's `Theme` (`qs.CustomTheme`). IPC target `wifi`: `toggle`, `open`, `close`, `isOpen`, `status`.
