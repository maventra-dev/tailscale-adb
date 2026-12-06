#!/system/bin/sh
# Tailscale ADB Guard — boot service (zero background daemon, zero battery drain)
MODDIR=${0%/*}

until [ "$(getprop sys.boot_completed)" = "1" ]; do
  [ -e "$MODDIR/disable" ] || [ -e "$MODDIR/remove" ] && exit 0
  sleep 3
done

[ -e "$MODDIR/disable" ] || [ -e "$MODDIR/remove" ] && exit 0

out=$(sh "$MODDIR/control.sh" apply </dev/null 2>&1)
printf '%s\n' "$out" > /data/adb/tailscale_adb/boot.log
