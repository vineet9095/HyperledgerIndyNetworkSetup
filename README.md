# TruSSINet - Hyperledger Indy Network

**Developed by:** Vineet Sen | Blockchain Developer
**Stack:** Hyperledger Indy + ACA-Py (Aries Cloud Agent Python)

A production-ready Self-Sovereign Identity (SSI) network with 4 Indy validator nodes, 3 ACA-Py agents (Issuer, Holder, Verifier), and supporting infrastructure.

---

## Architecture

```
TruSSINet Network (172.50.0.0/16)
│
├── Indy Validator Nodes
│   ├── node1  (172.50.0.11)  port 9701/9801
│   ├── node2  (172.50.0.12)  port 9702/9802
│   ├── node3  (172.50.0.13)  port 9703/9803
│   └── node4  (172.50.0.14)  port 9704/9804
│
├── ACA-Py Agents
│   ├── Issuer   → localhost:8030 (inbound) / localhost:8031 (admin API)
│   ├── Holder   → localhost:8040 (inbound) 4/ localhost:8041 (admin API)
│   └── Verifier → localhost:8050 (inbound) / localhost:8051 (admin API)
│
├── Infrastructure
│   ├── PostgreSQL      → localhost:5432  (wallet storage)
│   ├── Tails Server    → localhost:6543  (credential revocation)
│   ├── Ledger Explorer → localhost:9000  (VON Network browser)
│   ├── PgAdmin         → localhost:5050  (database UI)
│   └── Indy CLI        → docker exec -it indy_cli bash
│
└── BFT Consensus: f=1 (tolerates 1 faulty node)
```

---

## Prerequisites

- Docker & Docker Compose
- Python 3.x
- Git
- ~4GB free RAM (for all containers)

---

## Quick Start

### 1. Clone & Configure

```bash
git clone <repo-url>
cd TruSSINet

# Copy and edit environment variables
cp .env.example .env
nano .env   # Change all CHANGE_ME values
```

### 2. Initial Setup

```bash
# Creates directory structure and node configs
./setup.sh
```

### 3. Build Tails Server (first time only)

```bash
# Clone tails server repo
cd images && git clone --depth 1 https://github.com/bcgov/indy-tails-server.git && cd ..

# Build tails server image
cd images/indy-tails-server && docker build -t local-tails-server -f docker/Dockerfile.tails-server . && cd ../..
```

### 4. Build Docker Images (first time only)

```bash
# Build ACA-Py Agent Images
cd agents/aca-py/issuer && docker compose -f issuer-agent.yml build && cd ../../..
cd agents/aca-py/holder && docker compose -f holder-agent.yml build && cd ../../..
cd agents/aca-py/verifier && docker compose -f verifier-agent.yml build && cd ../../..

# Build VON Network Ledger Explorer Image
cd images && git clone --depth 1 https://github.com/bcgov/von-network.git & cd ..
cd images/von-network && docker build -t von-network-explorer . && cd ../..
```

# Verify all images are built
docker images | grep -E "issuer|holder|verifier|tails|von-network"
```

### 5. Start the Network

```bash
# Start Indy nodes + Postgres + CLI + Explorer + PgAdmin
./network.sh up

# Wait ~30-60 seconds for nodes to reach consensus
# Verify nodes are running:
docker logs indy_node1 2>&1 | tail -5
# Should show "ordered batch request" messages
```

### 6. Start Agents(Agent is Alerady Start Using This./network.sh up but if you want to run one by ont then you can use below commond)

```bash
cd agents/aca-py/issuer && docker compose -f issuer-agent.yml up -d && cd ../../..
cd agents/aca-py/holder && docker compose -f holder-agent.yml up -d && cd ../../..
cd agents/aca-py/verifier && docker compose -f verifier-agent.yml up -d && cd ../../..
```

### 7. Verify Everything is Running

```bash
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
```

Expected output: 11 containers (4 nodes + 3 agents + tails-server + postgres + pgadmin + cli + explorer)

---

## Network Management

### Start / Stop / Restart

```bash
./network.sh up        # Start Indy nodes + infrastructure
./network.sh down      # Stop everything + clean node logs & postgres data
./network.sh restart   # Restart the network
```

### Restart Stopped Containers

```bash
./restartContainer.sh
```

### Agent Management

```bash
# Issuer
cd agents/aca-py/issuer
docker compose -f issuer-agent.yml up -d      # Start
docker compose -f issuer-agent.yml down        # Stop
docker logs -f issuer-agent                    # Logs

# Holder
cd agents/aca-py/holder
docker compose -f holder-agent.yml up -d
docker compose -f holder-agent.yml down
docker logs -f holder-agent

# Verifier
cd agents/aca-py/verifier
docker compose -f verifier-agent.yml up -d
docker compose -f verifier-agent.yml down
docker logs -f verifier-agent
```

---

## Indy CLI Operations

### Quick Setup (Automated)

```bash
./run_indy_cli.sh
```

This script automatically creates the pool, wallet, imports trustee DIDs, and registers a Trustee NYM.

### Manual CLI Workflow

```bash
# Enter CLI container
docker exec -it indy_cli indy-cli
```

```
# Inside indy-cli:
pool create mycustompool gen_txn_file=/var/lib/indy/genesis/indy4/indy4/pool_transactions_genesis
pool connect mycustompool
wallet create mywallet key=123
wallet open mywallet key=123
did import /var/lib/indy/genesis/indy4/indy4/trustee_dids.json
did use GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL
ledger nym did=GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL verkey=CYM1dgJMTcrk27xs3fRzwjUDBviMnKapuwYuRnWai7jU role=TRUSTEE
```

---

## Register Issuer DID on Ledger

### Step 1: Create DID via Issuer Admin API

```bash
curl -X POST http://localhost:8031/wallet/did/create
```

Response will contain `did` and `verkey`.

### Step 2: Register DID as Endorser using Trustee

```bash
docker exec -it indy_cli indy-cli
```

```
pool connect mycustompool
wallet open mywallet key=123
did use GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL
ledger nym did=<ISSUER_DID> verkey=<ISSUER_VERKEY> role=ENDORSER
```

### Step 3: Set as Public DID

```bash
curl -X POST "http://localhost:8031/wallet/did/public?did=<ISSUER_DID>"
```

---

## Credential Issuance Flow

```
1. Issuer creates Schema        → POST /schemas
2. Issuer creates Cred Def      → POST /credential-definitions
3. Issuer creates Rev Registry  → POST /revocation/create-registry
4. Issuer ↔ Holder Connection   → POST /connections/create-invitation
5. Issue Credential             → POST /issue-credential-2.0/send
6. Holder stores credential
7. Verifier requests proof      → POST /present-proof-2.0/send-request
8. Holder presents proof
9. Verifier verifies proof
```

---

## Monitoring & Debugging

### Ledger Explorer (Browser)

```
http://localhost:9000
```

Browse Pool, Domain, Config ledger transactions via VON Network UI.

### Read Ledger via CLI

```bash
# Pool ledger (node registrations)
docker exec indy_node1 read_ledger --type pool

# Domain ledger (DIDs, schemas, cred defs)
docker exec indy_node1 read_ledger --type domain

# Latest transaction
docker exec indy_node1 read_ledger --type domain | tail -1
```

### Read Ledger via ACA-Py API

```bash
# Get transaction by seqNo
curl http://localhost:8031/ledger/get-txn?ledger_id=1&seq_no=1   # Pool
curl http://localhost:8031/ledger/get-txn?ledger_id=2&seq_no=8   # Domain
```

### PostgreSQL (PgAdmin)

```
http://localhost:5050
Email: (from .env PGADMIN_DEFAULT_EMAIL)
Password: (from .env PGADMIN_DEFAULT_PASSWORD)
```

### Check Node Health

```bash
docker logs indy_node1 2>&1 | tail -20
# Look for "ordered batch request" = consensus is working
```

### Check Agent Health

```bash
docker logs issuer-agent 2>&1 | tail -10
# Look for "Listening on..." = agent is ready
```

---

## Project Structure

```
TruSSINet/
├── docker-compose.yml              # Indy nodes + Postgres + CLI + Explorer + PgAdmin
├── .env                            # Environment variables (secrets)
├── .env.example                    # Template for .env
├── network.sh                      # Network lifecycle management
├── setup.sh                        # One-time directory/config setup
├── run_indy_cli.sh                 # Automated CLI setup script
├── restartContainer.sh             # Restart stopped containers
├── generate_Genesis.py             # Genesis file generator
│
├── config/
│   └── indy_config.py              # Indy node configuration
│
├── agents/
│   └── aca-py/
│       ├── issuer/
│       │   ├── issuer-agent.yml    # Issuer compose file
│       │   ├── Dockerfile          # ACA-Py image build
│       │   └── start.sh            # Agent startup script
│       ├── holder/
│       │   ├── holder-agent.yml
│       │   ├── Dockerfile
│       │   └── start.sh
│       ├── verifier/
│       │   ├── verifier-agent.yml
│       │   ├── Dockerfile
│       │   └── start.sh
│       ├── indy-tails-server/      # Tails server for revocation
│       └── data/
│           └── tails/              # Tails files storage
│
└── data/                           # Runtime data (gitignored)
    ├── genesis/indy4/              # Genesis files (single source of truth)
    │   ├── pool_transactions_genesis
    │   ├── domain_transactions_genesis
    │   └── trustee_dids.json
    ├── nodes/node{1-4}/            # Node keys & data
    ├── ledger/node{1-4}/           # Ledger storage
    ├── logs/node{1-4}/             # Node logs
    ├── postgres/                   # PostgreSQL data
    └── node-info/                  # Node metadata
```

---

## Environment Variables (.env)

| Variable | Description | Example |
|---|---|---|
| `POSTGRES_USER` | PostgreSQL username | `trueindypostgres` |
| `POSTGRES_PASSWORD` | PostgreSQL password | `your_secure_password` |
| `POSTGRES_DB` | Default database | `acapy_wallet` |
| `ISSUER_WALLET_KEY` | Issuer wallet encryption key | `random_secure_key` |
| `ISSUER_ADMIN_API_KEY` | Issuer admin API key | `random_api_key` |
| `HOLDER_WALLET_KEY` | Holder wallet encryption key | `random_secure_key` |
| `HOLDER_ADMIN_API_KEY` | Holder admin API key | `random_api_key` |
| `HOLDER_JWT_SECRET` | Holder multitenant JWT secret | `random_jwt_secret` |
| `VERIFIER_WALLET_KEY` | Verifier wallet encryption key | `random_secure_key` |
| `VERIFIER_ADMIN_API_KEY` | Verifier admin API key | `random_api_key` |
| `PGADMIN_DEFAULT_EMAIL` | PgAdmin login email | `admin@trussinet.com` |
| `PGADMIN_DEFAULT_PASSWORD` | PgAdmin login password | `your_password` |
| `INDY_LOG_LEVEL` | Node log level | `DEBUG` or `INFO` |

---

## API Endpoints

### Issuer Agent (localhost:8031)

| Endpoint | Method | Description |
|---|---|---|
| `/wallet/did/create` | POST | Create new DID |
| `/wallet/did/public` | POST | Set public DID |
| `/schemas` | POST | Create schema |
| `/credential-definitions` | POST | Create credential definition |
| `/revocation/create-registry` | POST | Create revocation registry |
| `/connections/create-invitation` | POST | Create connection invitation |
| `/issue-credential-2.0/send` | POST | Issue credential |

### Holder Agent (localhost:8041)

| Endpoint | Method | Description |
|---|---|---|
| `/connections/receive-invitation` | POST | Accept invitation |
| `/credentials` | GET | List stored credentials |
| `/present-proof-2.0/records` | GET | List proof requests |

### Verifier Agent (localhost:8051)

| Endpoint | Method | Description |
|---|---|---|
| `/present-proof-2.0/send-request` | POST | Request proof |
| `/present-proof-2.0/records` | GET | List proof records |

Full Swagger API docs available at: `http://localhost:8031/api/doc` (issuer), `8041` (holder), `8051` (verifier)

---

## Adding New Nodes (Production)

To add nodes to a running network (e.g., 4 → 7 nodes for f=2):

1. Add node5/6/7 services in `docker-compose.yml`
2. Start new containers: `docker compose up -d node5 node6 node7`
3. Get new node keys: `docker exec indy_node5 cat /var/lib/indy/keys/node5/verification_key`
4. Submit NODE transaction via Trustee DID in Indy CLI
5. New nodes join consensus automatically

**BFT Formula:** `f = (n-1)/3` — 4 nodes = f=1, 7 nodes = f=2

---

## Troubleshooting

### Nodes not reaching consensus
```bash
docker logs indy_node1 2>&1 | grep -i "error\|warning"
# Check genesis file exists at correct mount path
docker exec indy_node1 ls /var/lib/indy/genesis/indy4/indy4/
```

### Agent can't connect to ledger
```bash
# Ensure nodes are running and have consensus first
docker logs indy_node1 2>&1 | tail -5
# Should show "ordered batch request" messages
# Then start agents after ~60 seconds
```

### PostgreSQL role does not exist
```bash
# Delete old data and restart
rm -rf data/postgres/
docker compose down && docker compose up -d postgres
```

### Permission issues
```bash
sudo chown -R $(whoami):$(whoami) data/
sudo chmod -R 755 data/
```

---

## Tech Stack

| Component | Version |
|---|---|
| Hyperledger Indy Node | 1.2.0-bullseye |
| ACA-Py | 0.12-lts |
| Indy SDK | 1.16.0 |
| Python | 3.9 |
| PostgreSQL | 14 |
| Wallet Type | Askar |
| Docker Compose | v2 |

---

**Author:** Vineet Sen | Blockchain Developer
**Network:** TruSSINet - Trusted Self-Sovereign Identity Network
