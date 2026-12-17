#!/usr/bin/env bash
set -Eeuo pipefail
STATE=/etc/belirledim-tunnel
CADDY=/etc/caddy/Caddyfile
XRAY_CONFIG=/usr/local/etc/xray/config.json
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
[[ -f $STATE/client.json && -f $XRAY_CONFIG ]] || { echo 'Incomplete initial install'; exit 1; }
TUNNEL_PATH=$(python3 -c 'import json; print(json.load(open("/etc/belirledim-tunnel/client.json"))["outbounds"][0]["streamSettings"]["wsSettings"]["path"])')
if ! grep -Fq '@belirledim_tunnel path ' "$CADDY"; then
  python3 - "$CADDY" "$TUNNEL_PATH" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); s=p.read_text(); needle='   handle {'
if needle not in s: raise SystemExit('Caddy catch-all handler missing')
addition='   @belirledim_tunnel path '+sys.argv[2]+'\n   handle @belirledim_tunnel {\n       reverse_proxy 127.0.0.1:17864\n   }\n'
p.write_text(s.replace(needle,addition+needle,1))
PY
fi
chown root:xray "$XRAY_CONFIG"
chmod 640 "$XRAY_CONFIG"
/usr/local/bin/xray run -test -config "$XRAY_CONFIG"
caddy validate --config "$CADDY"
systemctl enable xray
systemctl restart xray
systemctl reload caddy
systemctl is-active --quiet xray
systemctl is-active --quiet caddy
echo 'INSTALL_OK'
echo 'BEGIN_CLIENT_CONFIG'
cat "$STATE/client.json"
echo 'END_CLIENT_CONFIG'
