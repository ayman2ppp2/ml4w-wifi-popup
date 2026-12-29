#!/usr/bin/env bash
# Toggle the Wi-Fi popup; run the previous click action if the shell isn't serving it.
# qs exits 0 even when the target is missing, so check its answer instead.
previous="$(dirname "$0")/networkmanager.before-wifi-popup.sh"
case "$(timeout 2 qs ipc call wifi isOpen 2>/dev/null)" in
    true | false) qs ipc call wifi toggle ;;
    *) [ -f "$previous" ] && exec bash "$previous" ;;
esac
