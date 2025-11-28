#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/logger.sh"

validate_environment() {
    log_info "Validating environment..."
    
    # Check if we're in the right directory
    if [[ ! -d "config" ]] || [[ ! -d "scripts" ]]; then
        log_error "Please run from the project root directory (TruSSINet)"
        return 1
    fi
    
    # Check dependencies
    local deps=("docker" "docker-compose" "python3")
    local missing_deps=()
    
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            missing_deps+=("$dep")
        fi
    done
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        log_error "Missing dependencies: ${missing_deps[*]}"
        return 1
    fi
    
    # Validate network parameters
    if [[ $NUM_NODES -lt 4 ]]; then
        log_error "NUM_NODES must be at least 4, got $NUM_NODES"
        return 1
    fi
    
    if [[ $NUM_NODES -gt 20 ]]; then
        log_error "NUM_NODES cannot exceed 20, got $NUM_NODES"
        return 1
    fi
    
    if [[ ! $BASE_SUBNET =~ ^[0-9]+\.[0-9]+\.[0-9]+\.$ ]]; then
        log_error "Invalid BASE_SUBNET format: $BASE_SUBNET"
        return 1
    fi
    
    if [[ $START_IP -lt 2 ]] || [[ $START_IP -gt 250 ]]; then
        log_error "START_IP must be between 2 and 250, got $START_IP"
        return 1
    fi
    
    log_success "Environment validation passed"
    return 0
}

validate_directories() {
    log_info "Validating directory structure..."
    
    local required_dirs=(
        "$GENESIS_DIR" "$NODES_DIR" "$LOG_DIR" "$LEDGER_DIR"
        "$BACKUP_DIR" "$CLI_LOCAL_DIR" "$PLUGINS_LOCAL_DIR" "$NODE_INFO_LOCAL_DIR"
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
