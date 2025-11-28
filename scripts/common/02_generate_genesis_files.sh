#!/usr/bin/env bash
set -euo pipefail

# -----------------------------
# Configuration
# -----------------------------
NUM_NODES=${NUM_NODES:-7}
BASE_SUBNET=${BASE_SUBNET:-172.50.0.}
NETWORK_NAME=${NETWORK_NAME:-indy7}

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NODES_DIR="$ROOT_DIR/data/nodes"
GENESIS_DIR="$ROOT_DIR/data/genesis/$NETWORK_NAME"

mkdir -p "$GENESIS_DIR"

POOL_FILE="$GENESIS_DIR/pool_transactions_genesis"
DOMAIN_FILE="$GENESIS_DIR/domain_transactions_genesis"

# Empty existing files
> "$POOL_FILE"
> "$DOMAIN_FILE"

echo "[INFO] Generating pool_transactions_genesis for $NUM_NODES nodes..."
for i in $(seq 1 $NUM_NODES); do
    NODE="node${i}"
    NODE_DIR="$NODES_DIR/$NODE"
    KEYS_DIR="$NODE_DIR/keys"
    INFO_FILE="$NODE_DIR/node_config.json"

    if [[ ! -f "$KEYS_DIR/node.keys" ]]; then
        echo "[ERROR] Node keys not found for $NODE. Generate keys first."
        exit 1
    fi

    if [[ ! -f "$KEYS_DIR/node_bls.key" ]]; then
        echo "[ERROR] Node BLS key not found for $NODE. Generate keys first."
        exit 1
    fi

    if [[ ! -f "$INFO_FILE" ]]; then
        echo "[ERROR] Node config not found for $NODE. Create node_config.json first."
        exit 1
    fi

    NODE_IP=$(jq -r '.node_ip' "$INFO_FILE")
    NODE_PORT=$(jq -r '.node_port' "$INFO_FILE")
    CLIENT_IP=$(jq -r '.client_ip' "$INFO_FILE")
    CLIENT_PORT=$(jq -r '.client_port' "$INFO_FILE")
    ALIAS=$NODE

    # Read keys
    VERKEY=$(jq -r '.verkey' "$KEYS_DIR/node.keys")
    BLSKEY=$(jq -r '.blskey' "$KEYS_DIR/node_bls.key")

    # Generate pool transaction entry
    cat >> "$POOL_FILE" << EOF
{"data": {"alias": "$ALIAS", "blskey": "$BLSKEY", "client_ip": "$CLIENT_IP", "client_port": $CLIENT_PORT, "node_ip": "$NODE_IP", "node_port": $NODE_PORT, "services": ["VALIDATOR"]}, "type": "0", "dest": "$ALIAS", "verkey": "$VERKEY", "txnMetadata": {"seqNo": $i, "txnTime": $(date +%s)}} 
EOF
done

# Create empty domain_transactions_genesis
touch "$DOMAIN_FILE"

echo "[SUCCESS] Genesis files generated:"
echo "  Pool: $POOL_FILE"
echo "  Domain: $DOMAIN_FILE"