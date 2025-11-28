#!/usr/bin/env bash

# Get the absolute root directory
get_root_dir() {
    local script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    echo "$(cd "$script_dir/.." && pwd)"
}

# Network Configuration
export NUM_NODES=${NUM_NODES:-7}
export BASE_SUBNET=${BASE_SUBNET:-172.50.0.}
export START_IP=${START_IP:-11}
export NETWORK_NAME=${NETWORK_NAME:-indy7}

# Directory Structure - use function to get absolute path
ROOT_DIR="$(get_root_dir)"
export ROOT_DIR
export GENESIS_DIR="$ROOT_DIR/data/genesis/$NETWORK_NAME"
export NODES_DIR="$ROOT_DIR/data/nodes"
export CONFIG_DIR="$ROOT_DIR/config"
export LOG_DIR="$ROOT_DIR/data/logs"
export LEDGER_DIR="$ROOT_DIR/data/ledger"
export BACKUP_DIR="$ROOT_DIR/data/backup"
export CLI_LOCAL_DIR="$ROOT_DIR/data/cli"
export PLUGINS_LOCAL_DIR="$ROOT_DIR/data/plugins"
export NODE_INFO_LOCAL_DIR="$ROOT_DIR/data/node-info"

# File Paths
export TRUSTEE_CSV="$ROOT_DIR/data/trustees.csv"
export STEWARD_CSV="$ROOT_DIR/data/stewards.csv"
export INDY_CONFIG_FILE="$CONFIG_DIR/indy_config.py"

# Display configuration
show_config() {
    echo "=== Network Configuration ==="
    echo "NETWORK_NAME: $NETWORK_NAME"
    echo "NUM_NODES: $NUM_NODES"
    echo "BASE_SUBNET: $BASE_SUBNET"
    echo "START_IP: $START_IP"
    echo "ROOT_DIR: $ROOT_DIR"
    echo "GENESIS_DIR: $GENESIS_DIR"
    echo "NODES_DIR: $NODES_DIR"
}
