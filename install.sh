#!/usr/bin/env bash
# Add the Wi-Fi popup to ML4W. Safe to run again, for example after an ML4W update.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
shell_dir="$HOME/.config/quickshell"
shell="$shell_dir/shell.qml"
click="$HOME/.config/ml4w/settings/networkmanager.sh"
previous="$HOME/.config/ml4w/settings/networkmanager.before-wifi-popup.sh"

die() { echo "Error: $*" >&2; exit 1; }

[ -f "$shell" ] && [ -f "$shell_dir/CustomTheme/Theme.qml" ] && [ -f "$click" ] ||
    die "ML4W with its Quickshell setup wasn't found in ~/.config. Nothing was changed."
grep -q '^ShellRoot {' "$shell" || die "$shell isn't laid out as expected. Nothing was changed."
for tool in qs nmcli; do command -v "$tool" >/dev/null || die "$tool is missing. Nothing was changed."; done
command -v iw >/dev/null || echo "Note: without iw, networks appear only when a scan ends."
command -v nm-connection-editor >/dev/null || echo "Note: without nm-connection-editor, the Network settings button does nothing."

mkdir -p "$shell_dir/WifiApp"
cp "$here/WifiApp/WifiWindow.qml" "$shell_dir/WifiApp/"

if ! grep -q '^import "WifiApp"' "$shell"; then
    cp "$shell" "$shell.before-wifi-popup"
    sed -i -e '0,/^ShellRoot {/s//import "WifiApp"\n\nShellRoot {\n    WifiWindow {}/' "$shell"
fi

if ! grep -q 'qs ipc call wifi' "$click"; then
    cp "$click" "$previous"
    cp "$here/networkmanager.sh" "$click"
    chmod +x "$click"
fi

# A running shell reloads itself when its files change.
for _ in {1..20}; do
    case "$(timeout 2 qs ipc call wifi isOpen 2>/dev/null || true)" in
        true | false)
            sleep 1
            qs ipc call theme-manager reload >/dev/null 2>&1 || true
            echo "Installed. Click the Wi-Fi icon, or run: qs ipc call wifi toggle"
            exit 0 ;;
    esac
    sleep 0.25
done
echo "Installed. Log out and back in to load it."
