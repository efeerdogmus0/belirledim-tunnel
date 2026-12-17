# Belirledim tunnel bootstrap

One-time Xray VLESS over WebSocket bootstrap for the existing `belirledim.kavram.ai` Caddy host. Ubuntu ARM64. The script makes a Caddy backup, binds Xray to localhost, validates both configs, and rolls Caddy back on failure. It generates a random UUID and path on the server. Do not put `client.json` in this repository.

In AWS Systems Manager Run Command, choose `AWS-RunShellScript`, target `i-0aa359840803fecfd`, and run:

```bash
curl -fsSL https://raw.githubusercontent.com/efeerdogmus0/belirledim-tunnel/main/install.sh -o /tmp/belirledim-tunnel-install.sh
sudo bash /tmp/belirledim-tunnel-install.sh
```

After `INSTALL_OK`, retrieve the client config with a second Run Command:

```bash
sudo cat /etc/belirledim-tunnel/client.json
```

The config is a secret. Keep it private. On Mac, install Xray from the official releases, then run `xray run -config client.json`. The SOCKS proxy listens at `127.0.0.1:10808`. Check with `curl --socks5-hostname 127.0.0.1:10808 https://www.instagram.com/`. A successful HTTPS response proves this path works on the current network.

For SSH after the client connects:

```bash
ssh -o 'ProxyCommand=nc -X 5 -x 127.0.0.1:10808 %h %p' -i ~/.ssh/belirledim-panel.pem ubuntu@172.31.12.215
```

If the network blocks the tunnel's WebSocket connection, SSH through it will also fail. This bootstrap does not guarantee access through MEB filtering.
