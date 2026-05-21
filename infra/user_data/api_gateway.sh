#!/bin/bash
set -e

exec > /var/log/api-gateway-setup.log 2>&1

ENGINE_IP="${ENGINE_IP}"

echo "=================================================="
echo "Starting API Gateway setup"
echo "Engine IP: $ENGINE_IP"
echo "=================================================="

# ==================================================
# Install nginx
# ==================================================

apt-get update -y

apt-get install -y nginx

# ==================================================
# Remove broken/default symlink if exists
# ==================================================

rm -f /etc/nginx/sites-enabled/default

# ==================================================
# Create nginx config
# ==================================================

cat > /etc/nginx/sites-available/default <<EOF
server {

    listen 80 default_server;
    listen [::]:80 default_server;

    server_name _;

    # ==========================================
    # iii HTTP API
    # ==========================================

    location /api/ {

        proxy_pass http://${ENGINE_IP}:3111;

        proxy_http_version 1.1;

        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    }

    # ==========================================
    # iii WebSocket
    # ==========================================

    location /ws {

        proxy_pass http://${ENGINE_IP}:49134;

        proxy_http_version 1.1;

        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";

        proxy_set_header Host \$host;
    }

    # ==========================================
    # Main routing
    # ==========================================

    location / {

        proxy_pass http://${ENGINE_IP}:3111;

        proxy_http_version 1.1;

        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    }
}
EOF

# ==================================================
# ENABLE SITE (IMPORTANT FIX)
# ==================================================

ln -sf \
  /etc/nginx/sites-available/default \
  /etc/nginx/sites-enabled/default

# ==================================================
# Test nginx config
# ==================================================

echo "=================================================="
echo "Testing nginx config"
echo "=================================================="

nginx -t

# ==================================================
# Enable + restart nginx
# ==================================================

systemctl enable nginx

systemctl restart nginx

# ==================================================
# Verification
# ==================================================

echo "=================================================="
echo "Checking port 80"
echo "=================================================="

ss -tulpn | grep :80 || true

echo "=================================================="
echo "Testing localhost"
echo "=================================================="

curl http://127.0.0.1/ || true

echo "=================================================="
echo "API Gateway setup complete"
echo "=================================================="