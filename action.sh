#!/system/bin/sh
# Tailscale ADB Guard — KernelSU / Magisk Action button handler
MODDIR=${0%/*}
echo "=== Tailscale ADB Guard ==="
sh "$MODDIR/control.sh" apply
echo ""
sh "$MODDIR/control.sh" summary
