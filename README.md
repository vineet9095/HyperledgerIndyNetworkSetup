# TruSSINet - Hyperledger Indy Network

**Developed by:** Vineet Sen | Blockchain Developer
**Stack:** Hyperledger Indy + ACA-Py (Aries Cloud Agent Python)

A production-ready Self-Sovereign Identity (SSI) network with 4 Indy validator nodes, 3 ACA-Py agents (Issuer, Holder, Verifier), and supporting infrastructure including W3C VC, OID4VCI/VP, BBS+ selective disclosure, and CHAPI support.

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
│   ├── Holder   → localhost:8040 (inbound) / localhost:8041 (admin API)
│   └── Verifier → localhost:8050 (inbound) / localhost:8051 (admin API)
│
├── Express API Server → localhost:3000
│   ├── Ledger Registration   (register trustee/endorser)
│   ├── W3C VC / BBS+         (OB3, CLR2, LER credentials)
│   ├── OID4VCI               (OpenID credential issuance)
│   ├── OID4VP                (OpenID verifiable presentations)
│   └── CHAPI                 (Credential Handler API)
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

Before starting, make sure the following are installed and running on your system:

```bash
# Check Docker
docker --version          # Required: Docker 20.x+
docker compose version    # Required: Docker Compose v2

# Check Node.js
node --version            # Required: Node.js 18.x+
npm --version

# Check Python
python3 --version         # Required: Python 3.x

# Check Git
git --version

# Check available RAM (~4GB needed for all containers)
free -h
```

---

## Start the Network

### Step 1: Configure Environment Variables

```bash
cp .env.example .env
nano .env   # Update passwords and API keys as needed
```

### Step 2: Build Docker Images (first time only)

```bash
# Build Tails Server
cd images && git clone --depth 1 https://github.com/bcgov/indy-tails-server.git && cd ..
cd images/indy-tails-server && docker build -t local-tails-server -f docker/Dockerfile.tails-server . && cd ../..

# Build VON Network Ledger Explorer
cd images && git clone --depth 1 https://github.com/bcgov/von-network.git && cd ..
cd images/von-network && docker build -t von-network-explorer . && cd ../..

# Build ACA-Py Agent Images
cd agents/aca-py/issuer && docker compose -f issuer-agent.yml build && cd ../../..
cd agents/aca-py/holder && docker compose -f holder-agent.yml build && cd ../../..
cd agents/aca-py/verifier && docker compose -f verifier-agent.yml build && cd ../../..

# Verify all images are built
docker images | grep -E "issuer|holder|verifier|tails|von-network"
```

### Step 3: Start the Network

```bash
./network.sh up
```

This single command will:
- Validate your `.env` configuration
- Start 4 Indy validator nodes
- Start PostgreSQL, Ledger Explorer, PgAdmin, Indy CLI
- Build Tails Server image (if not already built)
- Start Issuer, Holder, and Verifier ACA-Py agents sequentially

Wait ~30-60 seconds for nodes to reach consensus, then verify:

```bash
# Check all containers are running (expect 11 containers)
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# Check node consensus
docker logs indy_node1 2>&1 | tail -5
# Should show "ordered batch request" messages
```

### Step 4: Start the API Server

```bash
npm install        # Install dependencies (first time only)
npm start          # Start Express API server on port 3000
# OR
npm run dev        # Start with auto-reload (development)
```

---

## Stop / Restart Network

```bash
./network.sh down      # Stop everything + clean node logs & postgres data
./network.sh restart   # Restart the network
./restartContainer.sh  # Restart only stopped containers
```

---

## Testing

TruSSINet includes end-to-end tests that validate the complete SSI credential lifecycle. Make sure the network and API server are running before running tests.

### Run All Tests

```bash
npm test               # Run all tests (120s timeout)
```

### Run E2E Tests Only

```bash
npm run test:e2e       # Run end-to-end tests
```

### Test 1: Traditional Indy SSI Flow (`tests/e2e/ssi-flow.test.js`)

This test covers the full Indy credential lifecycle:

```
Step 1  Health Check
        ├── Verify Issuer, Holder, Verifier agents are reachable
        └── Verify Express API server is running

Step 2  Create Multitenant Wallets
        ├── Create isolated sub-wallet for Issuer
        └── Create isolated sub-wallet for Holder

Step 3  Establish Connections
        ├── Issuer ↔ Holder (OOB invitation, auto-accept)
        └── Verifier ↔ Holder (OOB invitation, auto-accept)

Step 4  DID & Schema Registration
        ├── Issuer creates local DID (method: sov, key: ed25519)
        ├── Register DID as Endorser on ledger via API
        ├── Set DID as public DID on Issuer
        └── Register schema (attributes: name, age, degree)

Step 5  Create Credential Definition
        └── Issuer creates cred def (no revocation)

Step 6  Issue Credential
        ├── Issuer sends credential to Holder (auto_issue)
        └── Holder receives and stores credential

Step 7  Proof Request & Verification
        ├── Verifier sends proof request (2 attributes + 1 predicate: age >= 18)
        ├── Holder responds with credential-backed proof
        └── Verifier verifies the presentation ✓
```

### Test 2: W3C VC with BBS+ Selective Disclosure (`tests/e2e/w3c-vc-flow.test.js`)

This test covers the W3C Verifiable Credentials flow with BBS+ signatures:

```
Step 1  Health Check
        └── Verify all agents and API server

Step 2  Create BBS+ DID
        └── Create did:key with Bls12381G2Key2020

Step 3  Establish Connections
        ├── Issuer ↔ Holder
        └── Verifier ↔ Holder

Step 4  Issue Open Badges 3.0 Credential
        └── W3C VC with BbsBlsSignature2020 proof

Step 5  Issue CLR 2.0 Credential
        └── Comprehensive Learner Record (student info, GPA, courses)

Step 6  Issue Learning & Employment Record (LER)
        └── Education history, employment history, skills

Step 7  Verifier Requests Selective Disclosure
        └── DIF Presentation Exchange with BbsBlsSignatureProof2020

Step 8  Holder Presents Verifiable Presentation
        └── Derived proof revealing only requested fields

Step 9  Verifier Verifies VP ✓
```

---

## API Endpoints

The Express API server runs on `localhost:3000` and provides the following endpoints:

### Ledger Registration

| Endpoint | Method | Description |
|---|---|---|
| `/api/register-trustee` | POST | Register Trustee DID on ledger |
| `/api/register-endorser` | POST | Register DID as Endorser (body: `{did, verkey}`) |

### W3C VC / BBS+ Selective Disclosure

| Endpoint | Method | Description |
|---|---|---|
| `/api/w3c/create-did-key-bbs` | POST | Create did:key with BLS12381G2 key |
| `/api/w3c/issue-ob3` | POST | Issue Open Badges 3.0 credential |
| `/api/w3c/issue-clr2` | POST | Issue CLR 2.0 credential |
| `/api/w3c/issue-ler` | POST | Issue Learning & Employment Record |
| `/api/w3c/credentials` | GET | List W3C credentials from holder |
| `/api/w3c/request-vp` | POST | Send VP request with BBS+ selective disclosure |
| `/api/w3c/verify-vp/:presExId` | GET | Verify W3C Verifiable Presentation |

### OID4VCI (OpenID for Credential Issuance)

| Endpoint | Method | Description |
|---|---|---|
| `/.well-known/openid-credential-issuer` | GET | Issuer metadata |
| `/api/oid4vci/create-offer` | POST | Create credential offer URI |
| `/api/oid4vci/token` | POST | Exchange pre-authorized code for access token |
| `/api/oid4vci/credential` | POST | Issue credential to OID4VCI wallet |

### OID4VP (OpenID for Verifiable Presentations)

| Endpoint | Method | Description |
|---|---|---|
| `/api/oid4vp/create-request` | POST | Create authorization request |
| `/api/oid4vp/response/:sessionId` | POST | Wallet posts VP token |
| `/api/oid4vp/status/:sessionId` | GET | Check VP verification status |

### CHAPI (Credential Handler API)

| Endpoint | Method | Description |
|---|---|---|
| `/api/chapi/wrap-vc` | POST | Wrap W3C VC for WebCredential compatibility |
| `/api/chapi/verify` | POST | Verify VP received via CHAPI |

### ACA-Py Agent Admin APIs

| Agent | Admin URL | Swagger Docs |
|---|---|---|
| Issuer | `http://localhost:8031` | `http://localhost:8031/api/doc` |
| Holder | `http://localhost:8041` | `http://localhost:8041/api/doc` |
| Verifier | `http://localhost:8051` | `http://localhost:8051/api/doc` |

---

## Monitoring & Debugging

### Ledger Explorer

Open `http://localhost:9000` in browser to browse Pool, Domain, and Config ledger transactions.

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

### Read Ledger via CLI

```bash
docker exec indy_node1 read_ledger --type pool      # Node registrations
docker exec indy_node1 read_ledger --type domain     # DIDs, schemas, cred defs
```

### Read Ledger via API

```bash
curl http://localhost:8031/ledger/get-txn?ledger_id=1&seq_no=1   # Pool
curl http://localhost:8031/ledger/get-txn?ledger_id=2&seq_no=8   # Domain
```

### PgAdmin

Open `http://localhost:5050` and login with credentials from your `.env` file.

---

## Troubleshooting

### Nodes not reaching consensus
```bash
docker logs indy_node1 2>&1 | grep -i "error\|warning"
docker exec indy_node1 ls /var/lib/indy/genesis/indy4/indy4/
```

### Agent can't connect to ledger
```bash
# Ensure nodes have consensus first (wait ~60 seconds after startup)
docker logs indy_node1 2>&1 | tail -5
```

### PostgreSQL role does not exist
```bash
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
| Node.js / Express | 18.x / 5.x |
| PostgreSQL | 14 |
| Wallet Type | Askar |
| Jest | 30.x |
| Docker Compose | v2 |

---

**Author:** Vineet Sen | Blockchain Developer
**Network:** TruSSINet - Trusted Self-Sovereign Identity Network
