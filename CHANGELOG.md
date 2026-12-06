# Changelog

## v1.3.0
- **Eliminated `AdbMulticastLock-comm` Wi-Fi Battery Drain & LAN mDNS Leak:** Configures `adbd` via `service.adb.listen_addrs="tcp:0,tcp:<port>"` so `adbd` sets its internal mDNS port to `0`, preventing Android `system_server` (`AdbdServicesManager`) from holding a permanent 24/7 `WifiManager.MulticastLock` (`AdbMulticastLock-comm`) and stopping `_adb._tcp` mDNS broadcasts (device name & serial) on local Wi-Fi networks, while automatically dropping the auxiliary ephemeral socket in `iptables`/`ip6tables`.

## v1.2.0
- Universal release for KernelSU, KernelSU Next, Magisk, and APatch.
- Added xtables lock-safe (`-w 5`) IPv4 (`100.64.0.0/10`) and IPv6 (`fd7a:115c:a1e0::/48`) firewall chains across `tun+` and `tailscale+` interfaces.
- Added non-disruptive `adbd` check so re-applying rules does not drop active ADB sessions.
- Added bilingual (English / Turkish) WebUI with live Tailscale IP detection, packet counters, custom TCP port (1024–65535), and localhost toggle.
- Added `action.sh` and clean `uninstall.sh` teardown.
