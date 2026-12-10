#!/bin/bash
# Indian egress routes, tried in order at boot; first route whose
# egress country is IN wins:
#   1. WireGuard (wireproxy userspace SOCKS5 127.0.0.1:1080)
#      - needs outbound UDP; Render appears to block it.
#   2. OpenVPN TCP 1443 (Surfshark in-del) - needs OVPN_USER/OVPN_PASS
#      env + /dev/net/tun; if tun works all egress is Indian.
#   3. Tor with Indian exit (SOCKS5 127.0.0.1:9050) - pure TCP.
# gost then serves authenticated WS proxy on $PORT chained to winner.
set -u

country_via_socks() { # $1=port
  curl -s -m 15 --socks5-hostname "127.0.0.1:$1" https://ipapi.co/country/ 2>/dev/null | tr -d ' \n'
}
country_direct() {
  curl -s -m 15 https://ipapi.co/country/ 2>/dev/null | tr -d ' \n'
}

echo "tun device: $(ls /dev/net/tun 2>/dev/null || echo MISSING)"

# --- Route 0: free Indian upstream proxies (GEO CHECK ONLY) ---
# UPSTREAM_PROXIES=comma list scheme://host:port. Render can dial any
# TCP port (sandbox cannot). First upstream whose https exit country
# is IN wins. WARNING: free proxies are untrusted - never send session
# cookies / QR activation through this route.
if [ -n "${UPSTREAM_PROXIES:-}" ]; then
  OLDIFS=$IFS; IFS=','
  for UP in $UPSTREAM_PROXIES; do
    IFS=$OLDIFS
    C=$(curl -s -m 12 --proxy-insecure -x "$UP" https://api.country.is/ 2>/dev/null \
        | sed -n 's/.*"country":"\([A-Z]*\)".*/\1/p')
    echo "upstream $UP egress country: ${C:-none}"
    if [ "$C" = "IN" ]; then
      echo "ROUTE=free-india-upstream (geo-check only, untrusted)"
      exec gost -L "ws://${PROXY_USER}:${PROXY_PASS}@:${PORT:-10000}?path=/ws" -F "$UP"
    fi
    IFS=','
  done
  IFS=$OLDIFS
fi

# --- Route 1: WireGuard ---
if [ -n "${WG_CONF_B64:-}" ]; then
  echo "$WG_CONF_B64" | base64 -d | grep -vE '^(Cookies|DNS) *=' > /tmp/wg.conf
  cat >> /tmp/wg.conf <<'CONF'

[Socks5]
BindAddress = 127.0.0.1:1080
CONF
  wireproxy -c /tmp/wg.conf > /tmp/wireproxy.log 2>&1 &
  sleep 8
  echo "--- wireproxy log ---"; cat /tmp/wireproxy.log || true
  C=$(country_via_socks 1080); echo "wireguard egress country: ${C:-none}"
  if [ "$C" = "IN" ]; then
    echo "ROUTE=wireguard"
    exec gost -L "ws://${PROXY_USER}:${PROXY_PASS}@:${PORT:-10000}?path=/ws" -F "socks5://127.0.0.1:1080"
  fi
fi

# --- Route 2: OpenVPN TCP 1443 ---
if [ -n "${OVPN_USER:-}" ] && [ -n "${OVPN_PASS:-}" ] && [ -e /dev/net/tun ]; then
  echo "trying OpenVPN TCP in-del..."
  if curl -fsSL -m 60 -o /tmp/ovpn.zip https://api.surfshark.com/v1/server/configurations \
     && cd /tmp && unzip -o -q ovpn.zip '*in-del*tcp*' && ls /tmp/*in-del*tcp* ; then
    CONF=$(ls /tmp/*in-del*tcp*.ovpn | head -1)
    printf '%s\n%s\n' "$OVPN_USER" "$OVPN_PASS" > /tmp/ovpn-auth.txt
    chmod 600 /tmp/ovpn-auth.txt
    openvpn --config "$CONF" --auth-user-pass /tmp/ovpn-auth.txt \
      --daemon --log /tmp/openvpn.log --verb 3 || true
    for i in $(seq 1 12); do
      sleep 5
      C=$(country_direct); echo "openvpn egress country: ${C:-none} (try $i)"
      [ "$C" = "IN" ] && break
    done
    echo "--- openvpn log tail ---"; tail -20 /tmp/openvpn.log || true
    if [ "${C:-}" = "IN" ]; then
      echo "ROUTE=openvpn-tcp"
      exec gost -L "ws://${PROXY_USER}:${PROXY_PASS}@:${PORT:-10000}?path=/ws"
    fi
    pkill openvpn || true
  else
    echo "openvpn config download/extract failed"
  fi
else
  echo "openvpn skipped (creds env or tun missing)"
fi

# --- Route 3: Tor Indian exit ---
echo "trying Tor exit {in}..."
mkdir -p /tmp/tor && chmod 700 /tmp/tor
tor --SocksPort 127.0.0.1:9050 --ExitNodes '{in}' --StrictNodes 1 \
  --DataDirectory /tmp/tor --Log "notice file /tmp/tor.log" \
  --ClientOnly 1 --AvoidDiskWrites 1 > /dev/null 2>&1 &
C=""
for i in $(seq 1 18); do
  sleep 10
  C=$(country_via_socks 9050); echo "tor egress country: ${C:-none} (try $i)"
  [ "$C" = "IN" ] && break
  grep -E "Bootstrapped|Problem|Failed" /tmp/tor.log 2>/dev/null | tail -2 || true
done
echo "--- tor log tail ---"; tail -15 /tmp/tor.log || true
if [ "$C" = "IN" ]; then
  echo "ROUTE=tor-in"
  exec gost -L "ws://${PROXY_USER}:${PROXY_PASS}@:${PORT:-10000}?path=/ws" -F "socks5://127.0.0.1:9050"
fi

# --- Fallback: wireguard chain anyway (may heal), never direct ---
echo "ROUTE=fallback-wireguard (no IN route proven)"
exec gost -L "ws://${PROXY_USER}:${PROXY_PASS}@:${PORT:-10000}?path=/ws" -F "socks5://127.0.0.1:1080"
