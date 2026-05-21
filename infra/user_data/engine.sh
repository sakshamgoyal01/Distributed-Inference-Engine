#!/bin/bash
set -e

exec > /var/log/engine-setup.log 2>&1

export HOME=/root
export PATH="/root/.local/bin:/usr/local/bin:/usr/bin:/bin"

echo "======================================"
echo "Installing iii engine"
echo "======================================"

apt-get update -y

apt-get install -y \
    curl \
    jq \
    unzip

curl -fsSL https://install.iii.dev/iii/main/install.sh | sh

ln -sf /root/.local/bin/iii /usr/local/bin/iii

iii --version

mkdir -p /opt/iii

cat > /opt/iii/config.yaml <<EOF
workers:
  - name: iii-http
    config:
      host: 0.0.0.0
      port: 3111
EOF

cat > /etc/systemd/system/iii-engine.service <<EOF
[Unit]
Description=iii Engine
After=network-online.target
Wants=network-online.target

[Service]
Type=simple

WorkingDirectory=/opt/iii

Environment="HOME=/root"
Environment="PATH=/root/.local/bin:/usr/local/bin:/usr/bin:/bin"

ExecStart=/usr/local/bin/iii --config /opt/iii/config.yaml

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload

systemctl enable iii-engine

systemctl restart iii-engine

sleep 10

echo "======================================"
echo "ENGINE STATUS"
echo "======================================"

systemctl status iii-engine --no-pager || true

echo "======================================"
echo "LISTENING PORTS"
echo "======================================"

ss -tulpn | grep 3111 || true
ss -tulpn | grep 49134 || true

echo "======================================"
echo "ENGINE SETUP COMPLETE"
echo "======================================"