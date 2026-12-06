#!/system/bin/sh
# Tailscale ADB Guard — atomic firewall & adbd controller (zero mDNS / zero MulticastLock drain)
PATH=/system/bin:/system/xbin:/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk:$PATH
export PATH

BASE=/data/adb/tailscale_adb
mkdir -p "$BASE" || exit 1
chmod 700 "$BASE"
CFG="$BASE/config.conf"
APPLIED_PORT_FILE="$BASE/applied.port"
APPLIED_EPHEMERAL_FILE="$BASE/applied.ephemeral"

if [ ! -f "$CFG" ]; then
  umask 077
  printf 'ENABLED=1\nPORT=5555\nALLOW_LOOPBACK=1\n' > "$CFG"
fi

fail() { echo "$*" >&2; exit 1; }

exec 9> "$BASE/control.lock"
flock -n 9 9>&9 || fail "Another operation is in progress."

ipt4() {
  iptables -w 5 "$@" 2>/dev/null || iptables "$@"
}

ipt6() {
  ip6tables -w 5 "$@" 2>/dev/null || ip6tables "$@"
}

load_cfg() {
  ENABLED=1
  PORT=5555
  ALLOW_LOOPBACK=1
  if [ -f "$CFG" ]; then
    val_en=$(sed -n 's/^ENABLED=//p' "$CFG" | head -n 1)
    val_pt=$(sed -n 's/^PORT=//p' "$CFG" | head -n 1)
    val_lb=$(sed -n 's/^ALLOW_LOOPBACK=//p' "$CFG" | head -n 1)
    case "$val_en" in 0|1) ENABLED=$val_en ;; esac
    case "$val_pt" in ''|*[!0-9]*) ;; *)
      if [ "$val_pt" -ge 1024 ] && [ "$val_pt" -le 65535 ]; then PORT=$val_pt; fi
      ;;
    esac
    case "$val_lb" in 0|1) ALLOW_LOOPBACK=$val_lb ;; esac
  fi
}

is_listening() {
  p=$1
  if command -v ss >/dev/null 2>&1; then
    ss -tln 2>/dev/null | grep -Eq "[:.]${p}[[:space:]]" && return 0
  fi
  netstat -tln 2>/dev/null | grep -Eq "[:.]${p}[[:space:]]"
}

get_adbd_ports() {
  ss -tlnp 2>/dev/null | awk '/"adbd"/ { n = split($4, a, ":"); if (a[n] ~ /^[0-9]+$/) print a[n] }' | sort -u
}

get_ts_ipv4() {
  ip -4 -o addr show 2>/dev/null | awk '
    $2 ~ /^(tun|tailscale)/ && $4 ~ /^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\./ {
      sub(/\/.*/, "", $4); print $4; exit
    }'
}

get_ts_ipv6() {
  ip -6 -o addr show 2>/dev/null | awk '
    $2 ~ /^(tun|tailscale)/ && tolower($4) ~ /^fd7a:115c:a1e0:/ {
      sub(/\/.*/, "", $4); print $4; exit
    }'
}

remove_port_jumps() {
  target_port=$1
  [ -n "$target_port" ] || return 0
  while ipt4 -D INPUT -p tcp --dport "$target_port" -j TS_ADB 2>/dev/null; do :; done
  while ipt6 -D INPUT -p tcp --dport "$target_port" -j TS_ADB6 2>/dev/null; do :; done
}

clean_ephemeral_drops() {
  if [ -f "$APPLIED_EPHEMERAL_FILE" ]; then
    for ep in $(cat "$APPLIED_EPHEMERAL_FILE" 2>/dev/null); do
      case "$ep" in ''|*[!0-9]*) continue ;; esac
      while ipt4 -D INPUT -p tcp --dport "$ep" -j DROP 2>/dev/null; do :; done
      while ipt6 -D INPUT -p tcp --dport "$ep" -j DROP 2>/dev/null; do :; done
    done
    rm -f "$APPLIED_EPHEMERAL_FILE"
  fi
}

protect_ephemeral_ports() {
  main_port=$1
  clean_ephemeral_drops
  new_eps=""
  for ep in $(get_adbd_ports); do
    [ "$ep" = "$main_port" ] && continue
    while ipt4 -D INPUT -p tcp --dport "$ep" -j DROP 2>/dev/null; do :; done
    while ipt6 -D INPUT -p tcp --dport "$ep" -j DROP 2>/dev/null; do :; done
    ipt4 -I INPUT 1 -p tcp --dport "$ep" -j DROP 2>/dev/null
    ipt6 -I INPUT 1 -p tcp --dport "$ep" -j DROP 2>/dev/null
    new_eps="$new_eps $ep"
  done
  [ -n "$new_eps" ] && printf '%s\n' $new_eps > "$APPLIED_EPHEMERAL_FILE"
}

wait_adbd_and_lock_ephemeral() {
  p=$1
  i=0
  while [ "$i" -lt 16 ] && ! is_listening "$p"; do
    sleep 0.25 2>/dev/null || sleep 1
    i=$((i + 1))
  done
  protect_ephemeral_ports "$p"
}

clean_legacy() {
  while ipt4 -D INPUT -p tcp --dport 5555 -j LPG_ADB 2>/dev/null; do :; done
  ipt4 -F LPG_ADB 2>/dev/null && ipt4 -X LPG_ADB 2>/dev/null
  while ipt6 -D INPUT -p tcp --dport 5555 -j LPG_ADB6 2>/dev/null; do :; done
  ipt6 -F LPG_ADB6 2>/dev/null && ipt6 -X LPG_ADB6 2>/dev/null
}

apply_firewall() {
  p=$1
  lb=$2

  ipt4 -N TS_ADB 2>/dev/null || ipt4 -F TS_ADB
  ipt4 -A TS_ADB -i tun+ -s 100.64.0.0/10 -j ACCEPT
  ipt4 -A TS_ADB -i tailscale+ -s 100.64.0.0/10 -j ACCEPT
  [ "$lb" = "1" ] && ipt4 -A TS_ADB -s 127.0.0.1/32 -j ACCEPT
  ipt4 -A TS_ADB -j DROP

  if [ -f "$APPLIED_PORT_FILE" ]; then
    old_p=$(cat "$APPLIED_PORT_FILE" 2>/dev/null)
    [ -n "$old_p" ] && [ "$old_p" != "$p" ] && remove_port_jumps "$old_p"
  fi
  remove_port_jumps "$p"
  ipt4 -I INPUT 1 -p tcp --dport "$p" -j TS_ADB || fail "Failed to insert IPv4 INPUT rule"

  ipt6 -N TS_ADB6 2>/dev/null || ipt6 -F TS_ADB6
  ipt6 -A TS_ADB6 -i tun+ -s fd7a:115c:a1e0::/48 -j ACCEPT
  ipt6 -A TS_ADB6 -i tailscale+ -s fd7a:115c:a1e0::/48 -j ACCEPT
  [ "$lb" = "1" ] && ipt6 -A TS_ADB6 -s ::1/128 -j ACCEPT
  ipt6 -A TS_ADB6 -j DROP

  ipt6 -I INPUT 1 -p tcp --dport "$p" -j TS_ADB6 || fail "Failed to insert IPv6 INPUT rule"

  clean_legacy
  printf '%s\n' "$p" > "$APPLIED_PORT_FILE"
}

teardown_firewall() {
  clean_ephemeral_drops
  if [ -f "$APPLIED_PORT_FILE" ]; then
    old_p=$(cat "$APPLIED_PORT_FILE" 2>/dev/null)
    remove_port_jumps "$old_p"
  fi
  remove_port_jumps "$PORT"
  remove_port_jumps 5555
  ipt4 -F TS_ADB 2>/dev/null && ipt4 -X TS_ADB 2>/dev/null
  ipt6 -F TS_ADB6 2>/dev/null && ipt6 -X TS_ADB6 2>/dev/null
  clean_legacy
  rm -f "$APPLIED_PORT_FILE"
}

start_adbd_nomdns() {
  p=$1
  want_addrs="tcp:0,tcp:$p"
  cur_prop=$(getprop service.adb.tcp.port)
  cur_addrs=$(getprop service.adb.listen_addrs)
  if [ "$cur_prop" != "$p" ] || [ "$cur_addrs" != "$want_addrs" ] || ! is_listening "$p"; then
    # Prepending tcp:0 sets adbd's internal mDNS port to 0, preventing system_server
    # (AdbdServicesManager) from registering _adb._tcp on wlan0 and holding AdbMulticastLock-comm 24/7.
    setprop service.adb.listen_addrs "$want_addrs"
    setprop service.adb.tcp.port "$p"
    stop adbd
    start adbd
  fi
  wait_adbd_and_lock_ephemeral "$p"
}

stop_adbd_tcp() {
  setprop service.adb.listen_addrs ""
  setprop service.adb.tcp.port -1
  stop adbd
  start adbd
}

load_cfg

case "$1" in
  apply)
    if [ "$ENABLED" = "1" ]; then
      apply_firewall "$PORT" "$ALLOW_LOOPBACK"
      start_adbd_nomdns "$PORT"
      echo "applied port=$PORT"
    else
      stop_adbd_tcp
      teardown_firewall
      echo "disabled"
    fi
    ;;
  restart-adbd)
    [ "$ENABLED" = "1" ] || fail "Enable Tailscale ADB first."
    apply_firewall "$PORT" "$ALLOW_LOOPBACK"
    setprop service.adb.listen_addrs "tcp:0,tcp:$PORT"
    setprop service.adb.tcp.port "$PORT"
    stop adbd
    start adbd
    wait_adbd_and_lock_ephemeral "$PORT"
    echo "restarted port=$PORT"
    ;;
  disable-adb)
    stop_adbd_tcp
    teardown_firewall
    echo "disabled"
    ;;
  save)
    new_en=$2
    new_pt=$3
    new_lb=${4:-1}
    case "$new_en" in 0|1) ;; *) fail "Invalid ENABLED flag (0 or 1)" ;; esac
    case "$new_pt" in ''|*[!0-9]*) fail "Port must be numeric" ;; esac
    [ "$new_pt" -ge 1024 ] && [ "$new_pt" -le 65535 ] || fail "Port must be between 1024 and 65535"
    case "$new_lb" in 0|1) ;; *) fail "Invalid ALLOW_LOOPBACK flag (0 or 1)" ;; esac
    umask 077
    printf 'ENABLED=%s\nPORT=%s\nALLOW_LOOPBACK=%s\n' "$new_en" "$new_pt" "$new_lb" > "$CFG.tmp" && mv -f "$CFG.tmp" "$CFG" || fail "Failed to write config"
    ENABLED=$new_en
    PORT=$new_pt
    ALLOW_LOOPBACK=$new_lb
    if [ "$ENABLED" = "1" ]; then
      apply_firewall "$PORT" "$ALLOW_LOOPBACK"
      start_adbd_nomdns "$PORT"
    else
      stop_adbd_tcp
      teardown_firewall
    fi
    echo "saved"
    ;;
  status)
    ts4=$(get_ts_ipv4)
    ts6=$(get_ts_ipv6)
    listening=0
    is_listening "$PORT" && listening=1
    fw_active=0
    ipt4 -S INPUT 2>/dev/null | grep -Fq -- "-p tcp -m tcp --dport $PORT -j TS_ADB" && fw_active=1
    if [ "$fw_active" = 0 ]; then
      ipt4 -S INPUT 2>/dev/null | grep -Fq -- "--dport $PORT -j TS_ADB" && fw_active=1
    fi
    accepted_pkts=$(ipt4 -L TS_ADB -v -n -x 2>/dev/null | awk '$3 == "ACCEPT" {sum += $1} END {print sum+0}')
    dropped_pkts=$(ipt4 -L TS_ADB -v -n -x 2>/dev/null | awk '$3 == "DROP" {sum += $1} END {print sum+0}')
    accepted6_pkts=$(ipt6 -L TS_ADB6 -v -n -x 2>/dev/null | awk '$3 == "ACCEPT" {sum += $1} END {print sum+0}')
    dropped6_pkts=$(ipt6 -L TS_ADB6 -v -n -x 2>/dev/null | awk '$3 == "DROP" {sum += $1} END {print sum+0}')
    printf 'enabled=%s\nport=%s\nallow_loopback=%s\nlistening=%s\nfirewall_active=%s\nts_ipv4=%s\nts_ipv6=%s\naccepted_pkts=%s\ndropped_pkts=%s\n' \
      "$ENABLED" "$PORT" "$ALLOW_LOOPBACK" "$listening" "$fw_active" "$ts4" "$ts6" \
      "$((accepted_pkts + accepted6_pkts))" "$((dropped_pkts + dropped6_pkts))"
    ;;
  summary)
    ts4=$(get_ts_ipv4)
    ts6=$(get_ts_ipv6)
    echo "Enabled       : $ENABLED"
    echo "TCP Port      : $PORT"
    if is_listening "$PORT"; then echo "ADBD Status   : Listening (mDNS/MulticastLock suppressed)"; else echo "ADBD Status   : Stopped"; fi
    if [ -n "$ts4" ]; then
      echo "Tailscale IPv4: $ts4"
      echo "Connect Cmd   : adb connect $ts4:$PORT"
    else
      echo "Tailscale IPv4: (VPN disconnected)"
    fi
    [ -n "$ts6" ] && echo "Tailscale IPv6: $ts6"
    ;;
  *)
    fail "Usage: $0 {apply|restart-adbd|disable-adb|save|status|summary}"
    ;;
esac
