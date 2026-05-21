# Alchemyst DevOps Internship Assignment

Distributed inference system using the **iii worker mesh** deployed across AWS EC2 instances in a private subnet. Workers communicate via WebSocket RPC through the iii engine. The inference endpoint is exposed publicly through an nginx API gateway.

---

## Architecture

```
                        Internet
                            |
                         Port 80
                            |
              +-------------v--------------+
              |      API Gateway VM        |  Public Subnet 10.0.2.0/24
              |   nginx reverse proxy      |  Public IP: 13.206.237.127
              |   proxy_pass engine:3111   |
              +-------------+--------------+
                            |
                   Private Subnet only
                   10.0.1.0/24
                            |
              +-------------v--------------+
              |        Engine VM           |  10.0.1.140
              |      iii engine            |
              |  HTTP  :3111               |
              |  WebSocket RPC  :49134     |
              +--------+----------+--------+
                       |          |
              WebSocket RPC    WebSocket RPC
                       |          |
          +------------v--+  +----v--------------+
          | Inference VM  |  |    Caller VM      |
          | 10.0.1.210    |  |    10.0.1.92      |
          | Python worker |  | TypeScript worker |
          | opt-125m model|  | HTTP trigger      |
          +---------------+  +-------------------+
```

### Request Flow

```
curl POST /v1/chat/completions
  --> nginx (API Gateway VM)
  --> iii engine HTTP :3111
  --> http::chat_completions  (Caller Worker)
  --> caller::get_inference   (Caller Worker via RPC)
  --> inference::run_inference (Inference Worker via RPC)
  --> facebook/opt-125m model
  --> response back through the chain
```

### VM Roles

| VM               | Subnet           | Instance  | Role                                       |
| ---------------- | ---------------- | --------- | ------------------------------------------ |
| API Gateway      | Public 10.0.2.x  | t3.small  | nginx reverse proxy, only public-facing VM |
| Engine           | Private 10.0.1.x | t3.small  | iii engine, WebSocket RPC hub + HTTP API   |
| Inference Worker | Private 10.0.1.x | t3.medium | Python worker, runs facebook/opt-125m      |
| Caller Worker    | Private 10.0.1.x | t3.small  | TypeScript worker, registers HTTP trigger  |

---

## API Reference

**Endpoint:** `POST /v1/chat/completions`

**Request body:**

```json
{
  "messages": [
    { "role": "system", "content": "You are a helpful assistant." },
    { "role": "user", "content": "What is 2 + 2?" }
  ],
  "max_new_tokens": 128
}
```

**Response:**

```json
{
  "response": "2 + 2 = 4.",
  "model": "facebook/opt-125m"
}
```

**curl command:**

```bash
curl -X POST http://13.206.237.127/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "messages": [
      {"role": "user", "content": "What is 2 + 2?"}
    ]
  }'
```

**Sample response:**

```json
{ "response": "2 + 2 = 4.", "model": "facebook/opt-125m" }
```

---

## Repository Structure

```
alchemyst-devops/
├── infra/
│   ├── main.tf                    # VPC, subnets, SGs, EC2 instances
│   ├── variables.tf               # Input variables
│   ├── terraform.tfvars.example   # Example vars file (copy and fill in)
│   └── user_data/
│       ├── engine.sh              # iii engine setup + systemd
│       ├── inference.sh           # Python worker + model download + systemd
│       ├── caller.sh              # TypeScript worker + npm + systemd
│       └── api_gateway.sh         # nginx setup + systemd
└── README.md
```

---

## Redeploy from Scratch

### Prerequisites

- AWS account with EC2 and VPC permissions
- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.0 installed
- AWS CLI installed and configured

### Step 1 — Clone the repo

```bash
git clone https://github.com/YOUR_USERNAME/alchemyst-devops
cd alchemyst-devops
```

### Step 2 — Configure AWS credentials

```bash
aws configure
# Access Key ID:     <your key>
# Secret Access Key: <your secret>
# Region:            ap-south-1
# Output format:     json
```

### Step 3 — Create EC2 key pair

Go to **AWS Console → EC2 → Key Pairs → Create key pair**

- Name: `iii-prod-key`
- Type: RSA
- Format: .pem
- Download and save the file

```bash
chmod 400 ~/Downloads/iii-prod-key.pem
```

### Step 4 — Set up variables

```bash
cp infra/terraform.tfvars.example infra/terraform.tfvars
```

Edit `infra/terraform.tfvars`:

```hcl
aws_region = "ap-south-1"
key_name   = "iii-prod-key"
your_ip    = "YOUR_PUBLIC_IP/32"
```

Get your public IP:

```bash
curl -s ifconfig.me
```

### Step 5 — Deploy

```bash
cd infra
terraform init
terraform apply -auto-approve
```

Terraform will output the 4 VM IPs when complete:

```
api_gateway_public_ip = "x.x.x.x"
engine_private_ip     = "10.0.1.x"
inference_private_ip  = "10.0.1.x"
caller_private_ip     = "10.0.1.x"
```

### Step 6 — Wait for setup to complete

The inference VM downloads the model (~500MB). Allow **12-15 minutes** after apply.

You can monitor progress:

```bash
# Add to ~/.ssh/config first (see SSH Access section below)
ssh ubuntu@<engine_private_ip> "sudo journalctl -u iii-engine -n 20 --no-pager"
ssh ubuntu@<inference_private_ip> "sudo journalctl -u iii-inference-worker -n 20 --no-pager"
ssh ubuntu@<caller_private_ip> "sudo journalctl -u iii-caller-worker -n 20 --no-pager"
```

### Step 7 — Test

```bash
curl -X POST http://$(cd infra && terraform output -raw api_gateway_public_ip)/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"messages": [{"role": "user", "content": "What is 2 + 2?"}]}'
```

### Step 8 — Tear down

```bash
cd infra
terraform destroy -auto-approve
```

---

## SSH Access

Add to `~/.ssh/config` on your local machine:

```
Host iii-gateway
    HostName 13.206.237.127
    User ubuntu
    IdentityFile ~/Downloads/iii-prod-key.pem
    ForwardAgent yes
    StrictHostKeyChecking no

Host 10.0.1.*
    User ubuntu
    IdentityFile ~/Downloads/iii-prod-key.pem
    ProxyJump iii-gateway
    ForwardAgent yes
    StrictHostKeyChecking no
```

Then connect directly to any VM:

```bash
ssh ubuntu@10.0.1.140   # engine
ssh ubuntu@10.0.1.210   # inference worker
ssh ubuntu@10.0.1.92    # caller worker
```

### Useful debug commands

```bash
# Check engine is running
ssh ubuntu@10.0.1.140 "sudo systemctl status iii-engine --no-pager"

# Check inference worker logs
ssh ubuntu@10.0.1.210 "sudo journalctl -u iii-inference-worker -n 50 --no-pager"

# Check caller worker logs
ssh ubuntu@10.0.1.92 "sudo journalctl -u iii-caller-worker -n 50 --no-pager"

# List all registered functions on the engine
ssh ubuntu@10.0.1.140 "curl -s http://localhost:3111/api/functions"

# Trigger inference directly via engine RPC
ssh ubuntu@10.0.1.140 "curl -s -X POST http://localhost:3111/api/trigger \
  -H 'Content-Type: application/json' \
  -d '{\"function_id\": \"inference::run_inference\", \"payload\": {\"messages\": [{\"role\": \"user\", \"content\": \"hello\"}]}}'"
```

---

## Network Hygiene

Only the API Gateway VM has a public IP. All other VMs are in a private subnet with no public IP assigned.

| VM               | Public IP | Inbound from internet |
| ---------------- | --------- | --------------------- |
| API Gateway      | Yes       | Port 80 only          |
| Engine           | No        | None                  |
| Inference Worker | No        | None                  |
| Caller Worker    | No        | None                  |

Workers connect **outbound** to the engine via WebSocket — they require no inbound ports. Internet traffic cannot reach any worker or the engine directly.

---

## Production Hardening

Before putting this in production I would address the following:

**Security**

- Add TLS termination via AWS ACM + ALB or Caddy on the gateway VM. Currently all traffic is plain HTTP and credentials could be intercepted.
- Add API key or JWT authentication on the nginx gateway so the inference endpoint is not open to anyone with the IP.
- Remove SSH ingress rules entirely. Use AWS Systems Manager Session Manager for shell access instead — it eliminates port 22 exposure with no key management required.
- Move any secrets to AWS Secrets Manager and inject at boot via IAM instance roles rather than embedding in user_data scripts.

**Reliability**

- Put an Application Load Balancer in front of the gateway with health check endpoints so unhealthy VMs are replaced automatically.
- Add systemd watchdog timers and restart limits to prevent workers from spinning in a crash loop silently.
- Pin all package versions with `pip freeze` and `package-lock.json` so rebuilds are deterministic and do not break on upstream changes.

**Observability**

- Install the CloudWatch agent on all VMs for centralised logs and metrics.
- Add alerting on inference latency P95, error rate, and worker disconnect events.
- Expose a `/health` endpoint on each service that checks model readiness, not just process liveness.

**Performance**

- Pre-bake the model weights and all dependencies into a custom AMI. Boot time drops from 12 minutes to under 2 minutes since there is nothing to download.

---

## Scaling to a 100x Larger Model

If the model were 100x larger (for example a 12B parameter model), I would make the following changes:

**Compute**
Switch the inference VM from `t3.medium` (CPU only) to a GPU instance such as `g4dn.xlarge` (NVIDIA T4, 16GB VRAM) or `g5.xlarge` (A10G, 24GB VRAM). The iii worker architecture requires no code changes — only the `instance_type` in `main.tf` needs updating.

**Model efficiency**
Use GGUF 4-bit quantized weights served via llama.cpp instead of full-precision Hugging Face transformers. This reduces memory requirements by roughly 4x, allowing larger models to fit on smaller GPU instances and significantly reducing cost.

**Storage**
Store model weights on Amazon EFS (shared NFS) mounted to all inference VMs. New inference VMs mount the volume at boot in seconds instead of downloading 50-100GB each time, reducing cold start from hours to under a minute.

**Horizontal scaling**
Run multiple inference worker VMs all connecting to the same iii engine. The engine automatically distributes RPC calls across all connected workers with no code changes. Add an Auto Scaling Group to the inference VMs so capacity scales with request volume.

**Request handling**
For models where inference takes 30+ seconds, switch to an async pattern: the caller worker returns a job ID immediately, and the client polls a `/v1/results/{job_id}` endpoint. This prevents HTTP gateway timeouts from causing lost work and allows the system to handle bursts without dropping requests.

**Cost**
Use EC2 Spot Instances for inference VMs to reduce GPU costs by up to 70%. The iii engine handles worker disconnects gracefully — if a Spot Instance is reclaimed, the engine routes traffic to remaining workers automatically.
