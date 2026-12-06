# Changelog

## v1.2.0
- Universal release for KernelSU, KernelSU Next, Magisk, and APatch.
- Added xtables lock-safe (`-w 5`) IPv4 (`100.64.0.0/10`) and IPv6 (`fd7a:115c:a1e0::/48`) firewall chains across `tun+` and `tailscale+` interfaces.
- Added non-disruptive `adbd` check so re-applying rules does not drop active ADB sessions.
- Added bilingual (English / Turkish) WebUI with live Tailscale IP detection, packet counters, custom TCP port (1024–65535), and localhost toggle.
- Added `action.sh` and clean `uninstall.sh` teardown.
