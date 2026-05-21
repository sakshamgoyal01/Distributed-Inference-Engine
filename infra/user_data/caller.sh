```bash
#!/bin/bash
set -e

exec > /var/log/caller-setup.log 2>&1

export HOME=/root
export PATH="/root/.local/bin:/usr/local/bin:/usr/bin:/bin"

ENGINE_IP="${ENGINE_IP}"

echo "======================================"
echo "Installing iii Caller Worker"
echo "======================================"

# ======================================
# Update packages
# ======================================

apt-get update -y

apt-get install -y \
    curl \
    jq \
    git \
    ca-certificates \
    gnupg \
    netcat-openbsd

# ======================================
# Install Node.js 20
# ======================================

mkdir -p /etc/apt/keyrings

curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
  | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg

echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_20.x nodistro main" \
  | tee /etc/apt/sources.list.d/nodesource.list

apt-get update -y

apt-get install -y nodejs

echo "======================================"
echo "NODE VERSION"
echo "======================================"

node -v
npm -v

# ======================================
# Install iii CLI
# ======================================

curl -fsSL https://install.iii.dev/iii/main/install.sh | sh

ln -sf /root/.local/bin/iii /usr/local/bin/iii

echo "======================================"
echo "III VERSION"
echo "======================================"

iii --version

# ======================================
# Wait for engine
# ======================================

echo "======================================"
echo "WAITING FOR ENGINE"
echo "======================================"

until nc -z ${ENGINE_IP} 49134; do
  echo "Engine websocket not ready yet..."
  sleep 5
done

echo "Engine websocket reachable"

# ======================================
# Create worker directory
# ======================================

mkdir -p /opt/caller-worker/src

cd /opt/caller-worker

# ======================================
# package.json
# ======================================

cat > package.json <<'EOF'
{
  "name": "caller-worker",
  "version": "1.0.0",
  "private": true,
  "type": "module",
  "scripts": {
    "start": "tsx src/worker.ts"
  },
  "dependencies": {
    "iii-sdk": "latest",
    "tsx": "^4.19.4",
    "typescript": "^5.8.3"
  }
}
EOF

# ======================================
# tsconfig.json
# ======================================

cat > tsconfig.json <<'EOF'
{
  "compilerOptions": {
    "target": "ES2020",
    "module": "ESNext",
    "moduleResolution": "Node",
    "esModuleInterop": true,
    "strict": false,
    "skipLibCheck": true
  }
}
EOF

# ======================================
# worker.ts
# ======================================

cat > src/worker.ts <<EOF
import {
  registerWorker
} from "iii-sdk";

const ENGINE_URL =
  process.env.III_URL ||
  "ws://${ENGINE_IP}:49134";

console.log(
  "================================"
);

console.log(
  "Starting caller worker"
);

console.log(
  "Connecting to engine:",
  ENGINE_URL
);

console.log(
  "================================"
);

async function main() {

  try {

    const worker: any =
      await registerWorker(
        ENGINE_URL,
        {
          workerId:
            "caller-worker"
        }
      );

    console.log(
      "Connected to engine"
    );

    // ====================================
    // RPC FUNCTION
    // ====================================

    worker.registerFunction(
      "caller::chat_completion",
      async (payload: any) => {

        try {

          console.log(
            "================================"
          );

          console.log(
            "Incoming request payload"
          );

          console.log(
            JSON.stringify(payload)
          );

          console.log(
            "Calling inference worker..."
          );

          const result =
            await worker.trigger({
              function_id:
                "inference::run_inference",
              payload
            });

          console.log(
            "Inference result:"
          );

          console.log(
            JSON.stringify(result)
          );

          return {

            status_code: 200,

            headers: {
              "Content-Type":
                "application/json"
            },

            body: {

              response:
                result?.response ||
                "No response returned"

            }
          };

        } catch (err: any) {

          console.error(
            "Caller worker error:"
          );

          console.error(err);

          return {

            status_code: 500,

            headers: {
              "Content-Type":
                "application/json"
            },

            body: {
              error:
                String(err)
            }
          };
        }
      }
    );

    console.log(
      "Registered caller::chat_completion"
    );

    // ====================================
    // HTTP TRIGGER
    // ====================================

    await worker.registerTrigger({
      type: "http",
      function_id:
        "caller::chat_completion",
      config: {
        api_path:
          "/v1/chat/completions",
        http_method:
          "POST"
      }
    });

    console.log(
      "Registered HTTP trigger"
    );

    // ====================================
    // HEARTBEAT
    // ====================================

    setInterval(() => {

      console.log(
        "Caller worker heartbeat"
      );

    }, 30000);

  } catch (err) {

    console.error(
      "Fatal startup error:"
    );

    console.error(err);

    process.exit(1);
  }
}

main();
EOF

# ======================================
# Install npm packages
# ======================================

echo "======================================"
echo "INSTALLING NPM PACKAGES"
echo "======================================"

npm install

# ======================================
# systemd service
# ======================================

cat > /etc/systemd/system/iii-caller-worker.service <<EOF
[Unit]
Description=iii Caller Worker
After=network-online.target
Wants=network-online.target

[Service]
Type=simple

WorkingDirectory=/opt/caller-worker

Environment="HOME=/root"
Environment="PATH=/usr/local/bin:/usr/bin:/bin"
Environment="III_URL=ws://${ENGINE_IP}:49134"

ExecStart=/usr/bin/npm start

Restart=always
RestartSec=5

StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

# ======================================
# Start service
# ======================================

systemctl daemon-reload

systemctl enable iii-caller-worker

systemctl restart iii-caller-worker

sleep 15

# ======================================
# Validation
# ======================================

echo "======================================"
echo "CALLER SERVICE STATUS"
echo "======================================"

systemctl status iii-caller-worker --no-pager || true

echo "======================================"
echo "CALLER LOGS"
echo "======================================"

journalctl -u iii-caller-worker -n 100 --no-pager || true

echo "======================================"
echo "CALLER SETUP COMPLETE"
echo "======================================"
```
