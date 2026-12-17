# Belirledim tunnel bootstrap

One-time Xray VLESS over WebSocket bootstrap for the existing `belirledim.kavram.ai` Caddy host. Ubuntu ARM64. The script makes a Caddy backup, binds Xray to localhost, validates both configs, and rolls Caddy back on failure. It generates a random UUID and path on the server. Do not put `client.json` in this repository.

In AWS Systems Manager Run Command, choose `AWS-RunShellScript`, target `i-0aa359840803fecfd`, and run:

```bash
curl -fsSL https://raw.githubusercontent.com/efeerdogmus0/belirledim-tunnel/main/install.sh -o /tmp/belirledim-tunnel-install.sh
sudo bash /tmp/belirledim-tunnel-install.sh
```

After `INSTALL_OK`, copy the JSON between `BEGIN_CLIENT_CONFIG` and `END_CLIENT_CONFIG` from the command output. The config is a secret. For MEB networks, the original WebSocket transport was blocked. Use `migrate-xhttp.sh` to migrate, then set client TLS ALPN to `http/1.1`. The MEB proxy presents its own certificate, so the client must pin the current certificate hash using `pinnedPeerCertSha256`. A pin can change when the network certificate rotates. Keep it private. On Mac, install Xray from the official releases, then run `xray run -config client.json`. The SOCKS proxy listens at `127.0.0.1:10808`. Check with `curl --socks5-hostname 127.0.0.1:10808 https://www.instagram.com/`. A successful HTTPS response proves this path works on the current network.

The XHTTP tunnel has been tested for HTTPS browsing from the MEB network. SSH through the SOCKS proxy timed out in testing, so further server management may still require AWS Systems Manager. Keep the client config private.
