# Instructions for AI agents

This repo adds a Wi-Fi popup to ML4W OS (Hyprland dotfiles). If your user gave you this link, they most likely want it installed. Read `install.sh` before running it.

## Made for ML4W 2.12.3: adapt it to your user's setup

**This widget was built for ML4W 2.12.3 with Hyprland 0.57, Quickshell 0.3.2 and the Waybar theme `ml4w-glass-center`.** Don't assume it fits another setup unchanged. Before installing, find out what your user runs:

```bash
cat ~/.config/ml4w/version*               # ML4W version
cat ~/.config/ml4w/settings/statusbar     # waybar or quickshell
echo "$XDG_CURRENT_DESKTOP"; qs --version
```

Compare the result with the list below, tell the user what needs to change, and customize it for them.

**Another ML4W version, bar or theme**

| What | Where | Why it may need changing |
| --- | --- | --- |
| Position | `margins { top: 56; right: 13 }` in `WifiWindow.qml` | Set by hand for one bar's height and icon position |
| Loading | `shell.qml` | `install.sh` expects a line starting with `ShellRoot {` and stops if there isn't one |
| Colors and font | `Theme.*` | Every name used must exist in that version's `CustomTheme/Theme.qml` |
| Icon font | `FiraCode Nerd Font` in the `Icon` component | Use a Nerd Font the user has |
| Click action | `~/.config/ml4w/settings/networkmanager.sh` | The bar's network icon must run this file |

**Hyprland without ML4W:** `install.sh` won't run, so install by hand. Provide a `CustomTheme/Theme.qml` singleton with the colors and `fontFamily` the widget uses, load `WifiWindow {}` from the user's own `shell.qml`, and have their bar or a shortcut run `qs ipc call wifi toggle`.

**Another window manager:** do the same, and also replace `HyprlandFocusGrab` and `import Quickshell.Hyprland`. They close the popup when the user clicks outside it, and work only on Hyprland. The popup also needs a compositor with layer-shell support, which GNOME doesn't have.

**Another network service:** it needs NetworkManager. It won't work with iwd or systemd-networkd alone.

Only ML4W 2.12.3 has been used for real. Everything else here is untested, so check the result with the user.

## Install on ML4W

1. Check that this is ML4W with Quickshell. Both files must exist: `~/.config/quickshell/shell.qml` and `~/.config/quickshell/CustomTheme/Theme.qml`. If not, don't run `install.sh`; adapt the widget by hand as described above.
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
