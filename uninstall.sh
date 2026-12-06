#!/system/bin/sh
# Tailscale ADB Guard — clean uninstall
MODDIR=${0%/*}
sh "$MODDIR/control.sh" disable-adb >/dev/null 2>&1
rm -rf /data/adb/tailscale_adb
