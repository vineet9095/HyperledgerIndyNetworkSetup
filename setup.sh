#!/usr/bin/env bash
# =============================================================================
# TruSSINet — One-time Setup Script
# Usage: ./setup.sh
# =============================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---------- Config (matches docker-compose.yml) ----------
NUM_NODES=4
NETWORK_NAME="indy4"
BASE_SUBNET="172.50.0."
START_IP=11

# ---------- Logging (from logger.sh) ----------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_header()  { echo -e "${BLUE}=====================================================${NC}"; \
                echo -e "${BLUE}  $1${NC}"; \
                echo -e "${BLUE}=====================================================${NC}"; }
log_info()    { echo -e "${BLUE}[INFO]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1" >&2; }
log_error()   { echo -e "${RED}[ERROR]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1" >&2; }
log_debug()   { if [[ "${DEBUG:-false}" == "true" ]]; then \
                    echo -e "${YELLOW}[DEBUG]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"; fi; }

# ---------- Validation (from validation.sh) ----------
validate_environment() {
    log_info "Validating environment..."

    # Must run from project root
    if [[ ! -f "$ROOT_DIR/docker-compose.yml" ]]; then
        log_error "Run this script from the TruSSINet project root directory."
        return 1
    fi

    # Check dependencies
    local deps=("docker" "python3")
    local missing=()
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &>/dev/null; then
            missing+=("$dep")
        fi
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Missing dependencies: ${missing[*]}"
        return 1
    fi

    # Validate NUM_NODES range
    if [[ $NUM_NODES -lt 4 ]]; then
        log_error "NUM_NODES must be at least 4, got $NUM_NODES"
        return 1
    fi
    if [[ $NUM_NODES -gt 20 ]]; then
        log_error "NUM_NODES cannot exceed 20, got $NUM_NODES"
        return 1
    fi

    # Validate BASE_SUBNET format (e.g. 172.50.0.)
    if [[ ! $BASE_SUBNET =~ ^[0-9]+\.[0-9]+\.[0-9]+\.$ ]]; then
        log_error "Invalid BASE_SUBNET format: $BASE_SUBNET (expected e.g. 172.50.0.)"
        return 1
    fi

    # Validate START_IP range
    if [[ $START_IP -lt 2 ]] || [[ $START_IP -gt 250 ]]; then
        log_error "START_IP must be between 2 and 250, got $START_IP"
        return 1
    fi

    # Check Docker daemon
    if ! docker info &>/dev/null; then
        log_error "Docker daemon is not running."
        return 1
    fi

    # Check .env file and secrets
    if [[ ! -f "$ROOT_DIR/.env" ]]; then
        log_error ".env file not found. Copy .env.example to .env and fill in secrets."
        return 1
    fi
    if grep -q "CHANGE_ME" "$ROOT_DIR/.env"; then
        log_error "Some secrets in .env are still CHANGE_ME placeholders. Fill them in first."
        return 1
    fi

    log_success "Environment validation passed"
    return 0
}

validate_directories() {
    log_info "Validating directory structure..."

    local required_dirs=(
        "$ROOT_DIR/data/genesis/$NETWORK_NAME"
        "$ROOT_DIR/data/nodes"
        "$ROOT_DIR/data/logs"
        "$ROOT_DIR/data/ledger"
        "$ROOT_DIR/data/backup"
        "$ROOT_DIR/data/cli"
        "$ROOT_DIR/data/plugins"
        "$ROOT_DIR/data/node-info"
    )

    for dir in "${required_dirs[@]}"; do
        if [[ ! -d "$dir" ]]; then
            log_error "Required directory missing: $dir"
            return 1
        fi
    done

    log_success "Directory structure validation passed"
    return 0
}

# ---------- Step 1: Create directory structure ----------
setup_directories() {
    log_header "Step 1: Creating Directory Structure"

    local dirs=(
        "$ROOT_DIR/data/genesis/$NETWORK_NAME"
        "$ROOT_DIR/data/logs"
        "$ROOT_DIR/data/ledger"
        "$ROOT_DIR/data/backup"
        "$ROOT_DIR/data/cli"
        "$ROOT_DIR/data/plugins"
        "$ROOT_DIR/data/node-info"
        "$ROOT_DIR/data/postgres"
        "$ROOT_DIR/agents/aca-py/data/tails"
    )

    for d in "${dirs[@]}"; do
        mkdir -p "$d"
        log_debug "Ensured: $d"
    done

    for i in $(seq 1 "$NUM_NODES"); do
        mkdir -p "$ROOT_DIR/data/nodes/node${i}/data"
        mkdir -p "$ROOT_DIR/data/nodes/node${i}/keys"
        mkdir -p "$ROOT_DIR/data/node-info/node${i}"
        log_debug "Ensured: data/nodes/node${i}/"
    done

    chmod -R 755 "$ROOT_DIR/data" 2>/dev/null || true

    validate_directories
    log_success "Directories ready"
}

# ---------- Step 2: Generate genesis files from node keys ----------
# setup_genesis() {
#     log_header "Step 2: Generating Genesis Files"

#     local dst="$ROOT_DIR/data/genesis/$NETWORK_NAME"
#     local pool_file="$dst/pool_transactions_genesis"
#     local domain_file="$dst/domain_transactions_genesis"

#     # Check jq dependency
#     if ! command -v jq &>/dev/null; then
#         log_error "jq is required but not installed. Run: sudo apt install jq"
#         exit 1
#     fi

#     # Empty existing files
#     > "$pool_file"
#     > "$domain_file"

#     log_info "Generating pool_transactions_genesis for $NUM_NODES nodes..."

#     for i in $(seq 1 "$NUM_NODES"); do
#         local node="node${i}"
#         local keys_dir="$ROOT_DIR/data/nodes/$node/keys"
#         local info_file="$ROOT_DIR/data/node-info/$node/node_config.json"

#         # Keys must exist (generated by container on first run)
#         if [[ ! -f "$keys_dir/node.keys" ]]; then
#             log_error "Key file missing: $keys_dir/node.keys"
#             log_error "Start containers once first so keys get generated, then re-run setup."
#             exit 1
#         fi
#         if [[ ! -f "$keys_dir/node_bls.key" ]]; then
#             log_error "BLS key file missing: $keys_dir/node_bls.key"
#             exit 1
#         fi
#         if [[ ! -f "$info_file" ]]; then
#             log_error "Node config missing: $info_file — run setup_nodes first"
#             exit 1
#         fi

#         local node_ip node_port client_ip client_port verkey blskey
#         node_ip=$(jq -r '.node_ip'     "$info_file")
#         node_port=$(jq -r '.node_port' "$info_file")
#         client_ip=$(jq -r '.client_ip' "$info_file")
#         client_port=$(jq -r '.client_port' "$info_file")
#         verkey=$(jq -r '.verkey'       "$keys_dir/node.keys")
#         blskey=$(jq -r '.blskey'       "$keys_dir/node_bls.key")

#         cat >> "$pool_file" <<EOF
# {"data": {"alias": "$node", "blskey": "$blskey", "client_ip": "$client_ip", "client_port": $client_port, "node_ip": "$node_ip", "node_port": $node_port, "services": ["VALIDATOR"]}, "type": "0", "dest": "$node", "verkey": "$verkey", "txnMetadata": {"seqNo": $i, "txnTime": $(date +%s)}}
# EOF
#         log_info "  $node → $node_ip (node: $node_port, client: $client_port)"
#     done

#     log_success "pool_transactions_genesis generated ($NUM_NODES nodes)"
#     log_success "domain_transactions_genesis created (empty)"
# }

# ---------- Step 3: Write node config JSON files ----------
setup_nodes() {
    log_header "Step 3: Writing Node Configuration"

    log_info "Node Network Configuration:"
    for i in $(seq 1 "$NUM_NODES"); do
        local node="node${i}"
        local node_ip="${BASE_SUBNET}$((START_IP + i - 1))"
        local node_port=$((9700 + i))
        local client_port=$((9800 + i))
        local info_dir="$ROOT_DIR/data/node-info/$node"

        cat > "$info_dir/node_config.json" <<EOF
{
    "node_name": "$node",
    "node_ip": "$node_ip",
    "node_port": $node_port,
    "client_ip": "$node_ip",
    "client_port": $client_port,
    "network_name": "$NETWORK_NAME"
}
EOF
        echo "  $node → $node_ip  (node port: $node_port, client port: $client_port)"
    done

    log_success "Node configs written for $NUM_NODES nodes"
}

# ---------- Main ----------
main() {
    log_header "TruSSINet Setup  |  Network: $NETWORK_NAME  |  Nodes: $NUM_NODES"
    echo ""

    validate_environment

    setup_directories
    # setup_genesis
    setup_nodes

    echo ""
    log_success "Setup complete!"
    echo ""
    echo "  Next step → start the network:"
    echo "    ./network.sh up"
    echo ""
}

main
