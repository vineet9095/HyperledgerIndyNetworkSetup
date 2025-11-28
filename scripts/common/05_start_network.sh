#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../../" && pwd)"

source "$SCRIPT_DIR/logger.sh"
source "$SCRIPT_DIR/validation.sh"
source "$ROOT_DIR/config/network_config.sh"

start_network() {
    log_header "Starting Indy Network"

    local compose_file="$ROOT_DIR/docker-compose.yml"

    if [[ ! -f "$compose_file" ]]; then
        log_error "Docker compose file not found: $compose_file"
        log_info "Run 04_generate_compose.sh first"
        return 1
    fi

    log_info "Checking Docker service..."
    if ! docker info > /dev/null 2>&1; then
        log_error "Docker service is not running"
        return 1
    fi

    log_info "Starting network with Docker Compose"
    log_info "Project: $NETWORK_NAME"
    log_info "Nodes: $NUM_NODES"

    export COMPOSE_PROJECT_NAME="indy_${NETWORK_NAME}"

    if docker-compose -f "$compose_file" up -d; then
        log_success "Docker containers started successfully"
    else
        log_error "Failed to start Docker containers"
        return 1
    fi

    log_info "Waiting for containers to initialize..."
    sleep 10

    log_info "Checking container status..."
    local running_containers
    running_containers=$(docker-compose -f "$compose_file" ps --services --filter "status=running" | wc -l)

    local expected=$((NUM_NODES + 1)) # nodes + CLI

    if [[ "$running_containers" -eq "$expected" ]]; then
        log_success "All $expected containers are running"
    else
        log_warning "Only $running_containers out of $expected containers are running"
        log_info "Run: docker-compose -f $compose_file ps"
    fi

    log_info "Network Information:"
    echo "  Network Name: $NETWORK_NAME"
    echo "  CLI Container: indy_cli"
    echo "  Node Containers: indy_node1 .. indy_node$NUM_NODES"
    echo ""
    echo "Useful Commands:"
    echo "  docker-compose -f docker-compose.yml ps"
    echo "  docker-compose -f docker-compose.yml logs node1"
    echo "  docker-compose -f docker-compose.yml exec indy_cli bash"
    echo "  docker-compose -f docker-compose.yml down"

    return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    if ! validate_environment; then
        exit 1
    fi
    start_network
fi