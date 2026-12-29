#!/usr/bin/env bash
# Remove the Wi-Fi popup and restore the previous click action.
set -euo pipefail

shell_dir="$HOME/.config/quickshell"
settings="$HOME/.config/ml4w/settings"

if [ -f "$shell_dir/shell.qml" ]; then
    sed -i -e '/^import "WifiApp"$/{N;s/^import "WifiApp"\n$//;/^$/d}' -e '/^ *WifiWindow {}$/d' "$shell_dir/shell.qml"
fi
if [ -f "$settings/networkmanager.before-wifi-popup.sh" ]; then
    cat "$settings/networkmanager.before-wifi-popup.sh" > "$settings/networkmanager.sh"
    rm "$settings/networkmanager.before-wifi-popup.sh"
fi
rm -f "$shell_dir/WifiApp/WifiWindow.qml" "$shell_dir/shell.qml.before-wifi-popup"
rmdir "$shell_dir/WifiApp" 2>/dev/null || true
echo "Removed."
