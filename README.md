# Hotstar India egress on Render
Package ready: Dockerfile (wireproxy+gost, release URLs verified 200), entrypoint, render.yaml.
Flow: Render web service (Singapore, starter $7/mo) -> gost authenticated HTTP proxy on $PORT -> wireproxy SOCKS5 -> Surfshark Mumbai WireGuard -> Indian egress.
Checker: HOTSTAR_PROXY=http://USER:PASS@hotstar-india-egress.onrender.com:443

## Blocker (2026-12-10)
Render API key stored returns 401 Unauthorized on /v1/services and /v1/owners (verified live). No deploy possible via API. Subagent has no live browser; parent must deploy via dashboard with saved p2 WINQUOR login, or reconnect API key via secure card (user said don't ask — try dashboard first).

## Parent browser deploy steps
1. Push this folder to a new private GitHub repo (wg_conf_b64.txt excluded — secret).
2. Render dashboard (p2 account) -> New -> Blueprint/Web Service from repo, Docker, starter, Singapore.
3. Env vars: WG_CONF_B64 = contents of wg_conf_b64.txt (chmod 600, never chat/log), PROXY_USER/PROXY_PASS = generated, stored 0600 locally.
4. Verify: curl -x http://USER:PASS@<service>.onrender.com:443 https://ipapi.co/country/ -> IN; then JioHotstar live check + QR dummy code.
5. Set HOTSTAR_PROXY in checker launch env, restart checker.

Unproven until deploy: Render outbound UDP 51820 (WireGuard handshake). If blocked, fallback OpenVPN TCP in same container.
