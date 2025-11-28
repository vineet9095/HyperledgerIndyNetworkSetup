#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../../" && pwd)"

source "$SCRIPT_DIR/logger.sh"
source "$SCRIPT_DIR/validation.sh"
source "$ROOT_DIR/config/network_config.sh"

setup_directories() {
    log_header "Setting up directory structure for Indy Network"

    #
    # Required folder paths (matching docker-compose.yml)
    #
    local REQUIRED_DIRS=(
        "$ROOT_DIR/data/nodes"
        "$ROOT_DIR/data/genesis/$NETWORK_NAME"
        "$ROOT_DIR/config"
        "$ROOT_DIR/data/logs"
        "$ROOT_DIR/data/ledger"
        "$ROOT_DIR/data/backup"
        "$ROOT_DIR/data/cli"
        "$ROOT_DIR/data/plugins"
        "$ROOT_DIR/data/node-info"
    )

    log_info "Creating main required directories..."
    for d in "${REQUIRED_DIRS[@]}"; do
        mkdir -p "$d"
        log_debug "Ensured: $d"
    done

    #
    # Create per-node data and keys directories
    #
    log_info "Creating node data/keys directories..."
    for i in $(seq 1 "$NUM_NODES"); do
        mkdir -p "$ROOT_DIR/data/nodes/node$i/data"
        mkdir -p "$ROOT_DIR/data/nodes/node$i/keys"

        log_debug "Ensured: data/nodes/node$i/data"
        log_debug "Ensured: data/nodes/node$i/keys"
    done

    #
    # Genesis files directory (pool + domain)
    #
    log_info "Ensuring genesis directory structure exists..."
    mkdir -p "$ROOT_DIR/data/genesis/$NETWORK_NAME"
    touch "$ROOT_DIR/data/genesis/$NETWORK_NAME/pool_transactions_genesis"
    touch "$ROOT_DIR/data/genesis/$NETWORK_NAME/domain_transactions_genesis"

    log_debug "Ensured: data/genesis/$NETWORK_NAME/*_transactions_genesis"

    #
    # Permissions (best effort)
    #
    log_info "Setting safe permissions (non-fatal)..."
    chmod -R 755 "$ROOT_DIR/data" "$ROOT_DIR/config" 2>/dev/null || true

    #
    # Validate
    #
    if validate_directories; then
        log_success "Directory structure is complete and valid"
    else
        log_error "Directory structure validation failed"
        return 1
    fi

    return 0
}

# Execute if run directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    setup_directories
    exit $?
fi