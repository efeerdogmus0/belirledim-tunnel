#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
STATE=/etc/belirledim-tunnel
CADDY=/etc/caddy/Caddyfile
XRAY_CONFIG=/usr/local/etc/xray/config.json
[[ -f $STATE/client.json && -f $XRAY_CONFIG ]] || { echo 'Existing tunnel missing'; exit 1; }
cp -a "$CADDY" "$STATE/Caddyfile.before-xhttp"
cp -a "$XRAY_CONFIG" "$STATE/config.before-xhttp.json"
cp -a "$STATE/client.json" "$STATE/client.before-xhttp.json"
rollback() {
 cp -a "$STATE/Caddyfile.before-xhttp" "$CADDY"
 cp -a "$STATE/config.before-xhttp.json" "$XRAY_CONFIG"
 cp -a "$STATE/client.before-xhttp.json" "$STATE/client.json"
 systemctl restart xray || true
 systemctl reload caddy || true
}
trap rollback ERR
python3 - <<'PY'
import json, os, re, uuid
from pathlib import Path
state=Path('/etc/belirledim-tunnel')
server_path=Path('/usr/local/etc/xray/config.json')
client_path=state/'client.json'
caddy_path=Path('/etc/caddy/Caddyfile')
server=json.loads(server_path.read_text())
client=json.loads(client_path.read_text())
old_path=client['outbounds'][0]['streamSettings']['wsSettings']['path']
new_path='/_tunnel_'+os.urandom(20).hex()
new_id=str(uuid.uuid4())
inbound=server['inbounds'][0]
inbound['settings']['clients']=[{'id':new_id}]
inbound['streamSettings']={'network':'xhttp','security':'none','xhttpSettings':{'path':new_path,'mode':'packet-up'}}
server_path.write_text(json.dumps(server,indent=2)+'\n')
server_path.chmod(0o640)
user=client['outbounds'][0]['settings']['vnext'][0]['users'][0]
user['id']=new_id
client['outbounds'][0]['streamSettings']={'network':'xhttp','security':'tls','tlsSettings':{'serverName':'belirledim.kavram.ai'},'xhttpSettings':{'path':new_path,'mode':'packet-up'}}
client_path.write_text(json.dumps(client,indent=2)+'\n')
client_path.chmod(0o600)
s=caddy_path.read_text()
s=re.sub(r'(?m)^\s*@belirledim_tunnel path [^\n]+\n\s*handle @belirledim_tunnel \{\n\s*reverse_proxy 127\.0\.0\.1:17864\n\s*\}\n','\n',s,count=1)
needle='   handle {'
if needle not in s: raise SystemExit('Expected catch-all handler missing')
route='   @belirledim_tunnel path '+new_path+'*\n   handle @belirledim_tunnel {\n       reverse_proxy 127.0.0.1:17864\n   }\n'
caddy_path.write_text(s.replace(needle,route+needle,1))
PY
chown root:xray "$XRAY_CONFIG"
/usr/local/bin/xray run -test -config "$XRAY_CONFIG"
caddy validate --config "$CADDY"
systemctl restart xray
systemctl reload caddy
systemctl is-active --quiet xray
systemctl is-active --quiet caddy
trap - ERR
echo 'XHTTP_INSTALL_OK'
echo 'BEGIN_CLIENT_CONFIG'
cat "$STATE/client.json"
echo 'END_CLIENT_CONFIG'
