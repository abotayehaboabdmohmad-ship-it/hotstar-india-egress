#!/bin/bash
set -e
# WG_CONF_B64: base64 of Surfshark in-mum.conf (secret, Render env only)
echo "$WG_CONF_B64" | base64 -d > /tmp/wg.conf
cat >> /tmp/wg.conf <<'CONF'

[Socks5]
BindAddress = 127.0.0.1:1080
CONF
wireproxy -c /tmp/wg.conf &
sleep 5
# Authenticated WebSocket proxy on Render $PORT (Cloudflare in front of
# Render blocks HTTP CONNECT / absolute-form proxying; WS passes).
# Chained via WireGuard SOCKS5 (India egress).
exec gost -L "ws://${PROXY_USER}:${PROXY_PASS}@:${PORT:-10000}?path=/ws" -F "socks5://127.0.0.1:1080"
