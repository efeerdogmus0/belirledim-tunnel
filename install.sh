#!/usr/bin/env bash
set -Eeuo pipefail
DOMAIN=belirledim.kavram.ai
CADDY=/etc/caddy/Caddyfile
XRAY_CONFIG=/usr/local/etc/xray/config.json
STATE=/etc/belirledim-tunnel
PORT=17864
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
[[ $(uname -m) == aarch64 ]] || { echo 'Expected ARM64'; exit 1; }
[[ -f $CADDY ]] || { echo 'Caddyfile missing'; exit 1; }
if [[ -f $STATE/client.json ]]; then echo 'Already installed. Client config is in /etc/belirledim-tunnel/client.json'; exit 0; fi
if [[ -e $XRAY_CONFIG && -s $XRAY_CONFIG ]]; then echo 'Existing Xray config found. Refusing to overwrite.'; exit 1; fi
if ! command -v xray >/dev/null; then
  curl -fsSL https://raw.githubusercontent.com/XTLS/Xray-install/main/install-release.sh -o /tmp/belirledim-xray-install.sh
  bash /tmp/belirledim-xray-install.sh install
fi
mkdir -p "$STATE"
chmod 700 "$STATE"
cp -a "$CADDY" "$STATE/Caddyfile.backup"
UUID=$(cat /proc/sys/kernel/random/uuid)
PATH_TOKEN=$(openssl rand -hex 20)
TUNNEL_PATH="/_tunnel_$PATH_TOKEN"
export UUID TUNNEL_PATH DOMAIN PORT CADDY XRAY_CONFIG STATE
python3 - <<'PY'
import json, os
from pathlib import Path
p=Path(os.environ['XRAY_CONFIG'])
server={'log':{'loglevel':'warning'},'inbounds':[{'tag':'tunnel','listen':'127.0.0.1','port':int(os.environ['PORT']),'protocol':'vless','settings':{'clients':[{'id':os.environ['UUID']}],'decryption':'none'},'streamSettings':{'network':'ws','security':'none','wsSettings':{'path':os.environ['TUNNEL_PATH']}}}],'outbounds':[{'protocol':'freedom','tag':'direct'}]}
p.write_text(json.dumps(server,indent=2)+'\n')
p.chmod(0o640)
client={'log':{'loglevel':'warning'},'inbounds':[{'listen':'127.0.0.1','port':10808,'protocol':'socks','settings':{'auth':'noauth','udp':False}}],'outbounds':[{'protocol':'vless','settings':{'vnext':[{'address':os.environ['DOMAIN'],'port':443,'users':[{'id':os.environ['UUID'],'encryption':'none'}]}]},'streamSettings':{'network':'ws','security':'tls','tlsSettings':{'serverName':os.environ['DOMAIN']},'wsSettings':{'path':os.environ['TUNNEL_PATH'],'headers':{'Host':os.environ['DOMAIN']}}}}]}
cp=Path(os.environ['STATE'])/'client.json'
cp.write_text(json.dumps(client,indent=2)+'\n')
cp.chmod(0o600)
c=Path(os.environ['CADDY'])
s=c.read_text()
needle='   handle {'
if needle not in s: raise SystemExit('Expected Caddy catch-all handler not found')
addition='   @belirledim_tunnel path '+os.environ['TUNNEL_PATH']+'\n   handle @belirledim_tunnel {\n       reverse_proxy 127.0.0.1:'+os.environ['PORT']+'\n   }\n'
c.write_text(s.replace(needle,addition+needle,1))
PY
rollback() { cp -a "$STATE/Caddyfile.backup" "$CADDY"; systemctl reload caddy || true; systemctl stop xray || true; }
trap rollback ERR
chown root:xray "$XRAY_CONFIG"
/usr/local/bin/xray run -test -config "$XRAY_CONFIG"
caddy validate --config "$CADDY"
systemctl enable --now xray
systemctl restart xray
systemctl reload caddy
systemctl is-active --quiet xray
systemctl is-active --quiet caddy
trap - ERR
echo 'INSTALL_OK'
echo 'BEGIN_CLIENT_CONFIG'
cat "$STATE/client.json"
echo 'END_CLIENT_CONFIG'
