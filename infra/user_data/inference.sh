```bash
#!/bin/bash
set -e

exec > /var/log/inference-setup.log 2>&1

export HOME=/root
export PATH="/root/.local/bin:/usr/local/bin:/usr/bin:/bin"

ENGINE_IP="${ENGINE_IP}"

echo "======================================"
echo "Installing iii Inference Worker"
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
# Wait for engine websocket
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

mkdir -p /opt/inference-worker/src

cd /opt/inference-worker

# ======================================
# package.json
# ======================================

cat > package.json <<'EOF'
{
  "name": "inference-worker",
  "private": true,
  "type": "module",
  "scripts": {
    "start": "tsx src/worker.ts"
  },
  "dependencies": {
    "iii-sdk": "latest",
    "@xenova/transformers": "^2.17.2",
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

cat > src/worker.ts <<'EOF'
import {
  registerWorker
} from "iii-sdk";

import {
  pipeline
} from "@xenova/transformers";

const ENGINE_URL =
  process.env.III_URL ||
  "ws://localhost:49134";

console.log("================================");
console.log("Starting inference worker");
console.log("Connecting to engine:", ENGINE_URL);
console.log("================================");

console.log("Loading model...");

const generator =
  await pipeline(
    "text-generation",
    "Xenova/distilgpt2"
  );

console.log(
  "Model loaded successfully"
);

const worker =
  await registerWorker(
    ENGINE_URL,
    {
      workerId:
        "inference-worker"
    }
  );

console.log(
  "Connected to engine"
);

worker.registerFunction(
  "inference::run_inference",
  async (payload) => {

    try {

      console.log("================================");
      console.log("Inference request received");
      console.log(JSON.stringify(payload));
      console.log("================================");

      const body =
        payload?.body || payload;

      const messages =
        body?.messages || [];

      if (
        !Array.isArray(messages) ||
        messages.length === 0
      ) {

        return {
          response:
            "No messages provided"
        };
      }

      const prompt =messages.map((m) => m.role + ": " + m.content).join("\n");

      console.log(
        "Generated prompt:"
      );

      console.log(prompt);

      const result =
        await generator(
          prompt,
          {
            max_new_tokens: 60,
            temperature: 0.7,
            repetition_penalty: 1.1
          }
        );

      console.log(
        "Raw model result:"
      );

      console.log(
        JSON.stringify(result)
      );

      let generatedText =
        result?.[0]?.generated_text ||
        "";

      generatedText =
        generatedText
          .replace(prompt, "")
          .trim();

      if (!generatedText) {

        generatedText =
          "The model could not generate a response.";
      }

      console.log(
        "Generated text:"
      );

      console.log(generatedText);

      return {
        response:
          generatedText
      };

    } catch (err) {

      console.error(
        "Inference error:"
      );

      console.error(err);

      return {
        response:
          "Inference failed",
        error:
          String(err)
      };
    }
  }
);

console.log(
  "Registered inference::run_inference"
);

setInterval(() => {

  console.log(
    "Inference heartbeat"
  );

}, 30000);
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

cat > /etc/systemd/system/iii-inference-worker.service <<EOF
[Unit]
Description=iii Inference Worker
After=network-online.target
Wants=network-online.target

[Service]
Type=simple

WorkingDirectory=/opt/inference-worker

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

systemctl enable iii-inference-worker

systemctl restart iii-inference-worker

sleep 20

# ======================================
# Verification
# ======================================

echo "======================================"
echo "INFERENCE STATUS"
echo "======================================"

systemctl status iii-inference-worker --no-pager || true

echo "======================================"
echo "INFERENCE LOGS"
echo "======================================"

journalctl -u iii-inference-worker -n 100 --no-pager || true

echo "======================================"
echo "INFERENCE SETUP COMPLETE"
echo "======================================"
```
