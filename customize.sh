SKIPUNZIP=0

ui_print "- Installing Tailscale ADB Guard..."

# Clean up legacy lpg_adb_tailscale module if present
if [ -d /data/adb/modules/lpg_adb_tailscale ]; then
  ui_print "- Migrating from legacy lpg_adb_tailscale..."
  touch /data/adb/modules/lpg_adb_tailscale/remove
fi

mkdir -p /data/adb/tailscale_adb
chmod 700 /data/adb/tailscale_adb
if [ ! -f /data/adb/tailscale_adb/config.conf ]; then
  printf 'ENABLED=1\nPORT=5555\nALLOW_LOOPBACK=1\n' > /data/adb/tailscale_adb/config.conf
  chmod 600 /data/adb/tailscale_adb/config.conf
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/control.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755

touch "$MODPATH/skip_mount"
ui_print "- Done! Reboot or open WebUI to manage."
