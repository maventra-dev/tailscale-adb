# Tailscale ADB Guard

KernelSU / KernelSU Next / Magisk / APatch module that enables Wireless TCP ADB on boot while strictly locking network access to **Tailscale VPN interfaces (`tun+` / `tailscale+`)** at the Linux kernel netfilter (`iptables` / `ip6tables`) layer.

---

## Features (English)

- **Strict Kernel Firewall Isolation:**
  - Accepts TCP port `5555` (configurable `1024–65535`) **only** when arriving over `tun+` or `tailscale+` from Tailscale IPv4 (`100.64.0.0/10`) or Tailscale IPv6 ULA (`fd7a:115c:a1e0::/48`), plus optional `localhost` (`127.0.0.1` / `::1`) for on-device tools like Termux/LADB.
  - Blocks public Wi-Fi, LAN neighbors, cellular WAN, and mobile carrier CGNAT (`100.64.0.0/10` on `rmnet+` is dropped because it does not arrive via `tun+` / `tailscale+`).
  - Standard RSA/Ed25519 ADB key authorization (`adb_keys`) remains fully enforced by Android.
- **Zero Battery Drain & No `AdbMulticastLock` / mDNS Leak:** Runs once at `sys.boot_completed=1` with `xtables` lock safety (`-w 5`) and exits immediately (`0.00%` idle CPU). Suppresses Android's `AdbdServicesManager` `_adb._tcp` registration so `system_server` never holds a 24/7 `AdbMulticastLock-comm` Wi-Fi multicast wakelock and never broadcasts your device serial/name over LAN mDNS.
- **Built-in Bilingual WebUI (EN / TR):** View your live Tailscale IP, copy `adb connect <ip>:<port>`, monitor accepted vs. dropped packet counters, change the TCP port, or toggle ADB without rebooting.
- **Action Button Support:** Tap **Action** in KernelSU / Magisk Manager to re-apply firewall rules and display the current connection command.

### Installation
1. Download the latest `.zip` from [Releases](https://github.com/maventra-dev/tailscale-adb/releases).
2. Flash in **KernelSU**, **KernelSU Next**, **APatch**, or **Magisk** and reboot.
3. Connect from any authorized machine on your tailnet:
   ```bash
   adb connect <your-tailscale-ip>:5555
   ```

---

## Özellikler (Türkçe)

- **Çekirdek Düzeyinde Güvenlik Duvarı:**
  - TCP `5555` (veya `1024–65535` arası seçtiğiniz) portuna **yalnızca** `tun+` / `tailscale+` tünel arayüzünden gelen Tailscale IPv4 (`100.64.0.0/10`) ve IPv6 (`fd7a:115c:a1e0::/48`) adreslerinden izin verir.
  - Ortak Wi-Fi ağlarını, yerel ağdaki diğer cihazları ve mobil operatör CGNAT adreslerini (`tun+` koşulu sayesinde) çekirdek seviyesinde `DROP` ile engeller. VPN kapalıyken dışarıdan hiçbir bağlantı kabul edilmez.
- **Sıfır Pil Tüketimi ve `AdbMulticastLock` / mDNS Koruması:** Açılışta tek sefer çalışıp çıkar; arka planda çalışan döngü veya servis yoktur (`xtables -w 5` kilit korumalı). Android `system_server` (`AdbdServicesManager`) tarafından Wi-Fi üzerinde 7/24 tutulan `AdbMulticastLock-comm` multicast wakelock kilidini ve `_adb._tcp` yerel ağ mDNS yayınını tamamen engeller.
- **Çift Dilli WebUI (TR / EN):** KernelSU Next / APatch içinden Tailscale IP adresinizi görün, tek dokunuşla `adb connect` komutunu kopyalayın, kabul edilen / engellenen paket sayaçlarını izleyin ve portu değiştirin.

## License
MIT
