#!/bin/bash

# Base Paths (Current directory is considered as BASE)
BASE_PATH="$(pwd)"
ISSUER_PATH="$BASE_PATH/agents/aca-py/issuer"
HOLDER_PATH="$BASE_PATH/agents/aca-py/holder"
VERIFIER_PATH="$BASE_PATH/agents/aca-py/verifier"
LEDGER_PATH="$BASE_PATH/data/ledger"
TAILS_PATH="$BASE_PATH/agents/aca-py/data/tails"

log_success() {
    echo -e "\e[32m✔ $1\e[0m"
}

log_error() {
    echo -e "\e[31m✘ $1\e[0m"
}

start_network() {
    echo "Starting Indy Network..."
    cd "$BASE_PATH" || exit

    local compose_file="$BASE_PATH/docker-compose.yml"

    if [[ ! -f "$compose_file" ]]; then
        log_error "Docker compose file not found: $compose_file"
        echo "Run scripts/common/04_generate_compose.sh first"
        return 1
    fi

    echo "Checking Docker service..."
    if ! docker info >/dev/null 2>&1; then
        log_error "Docker is not running"
        return 1
    fi

    echo "Starting Indy Network containers..."
    if docker compose -f "$compose_file" up -d --build; then
        log_success "Indy Network started"
    else
        log_error "Failed to start Indy Network"
        return 1
    fi

    sleep 12

    echo "Checking Indy Tails Server Image..."

    if docker images -q local-tails-server >/dev/null 2>&1 && \
       [[ -n "$(docker images -q local-tails-server)" ]]; then
        
        log_success "Tails Server image already exists — skipping build"
    
    else
        echo "Building Indy Tails Server..."
        cd "$TAILS_SERVER_PATH" || exit
        if docker build -t local-tails-server -f docker/Dockerfile.tails-server .; then
            log_success "Tails Server Image Built"
        else
            log_error "Failed to Build Tails Server Image"
            return 1
        fi
    fi

    sleep 4


    echo "Starting Issuer Agent..."
    cd "$ISSUER_PATH" || exit
    docker compose -f issuer-agent.yml up -d --build
    log_success "Issuer Agent UP"


    sleep 3

    echo "Starting Holder Agent..."
    cd "$HOLDER_PATH" || exit
    docker compose -f holder-agent.yml up -d --build
    log_success "Holder Agent UP"

    sleep 3

    echo "Starting Verifier Agent..."
    cd "$VERIFIER_PATH" || exit
    docker compose -f verifier-agent.yml up -d --build
    log_success "Verifier Agent UP"

    echo "All services started successfully!"
}

stop_network() {

    echo "Stopping Verifier Agent..."
    cd "$VERIFIER_PATH" || exit
    docker compose -f verifier-agent.yml down
    log_success "Verifier Stopped"

    echo "Stopping Holder Agent..."
    cd "$HOLDER_PATH" || exit
    docker compose -f holder-agent.yml down
    log_success "Holder Stopped"

    echo "Stopping Issuer Agent..."
    cd "$ISSUER_PATH" || exit
    docker compose -f issuer-agent.yml down
    log_success "Issuer Stopped"

    echo "Stopping Indy Network..."
    cd "$BASE_PATH" || exit
    docker compose down -v
    log_success "Indy Network Stopped"

    echo "Cleaning ledger data..."
    for node in "$LEDGER_PATH"/node*; do
        LAST_FOLDER="$node/indy7/data/$(basename "$node")"

        if [[ -d "$LAST_FOLDER" ]]; then
            echo "Deleting $LAST_FOLDER ..."
            rm -rf "$LAST_FOLDER"
        else
            echo "No folder found: $LAST_FOLDER"
        fi
    done

    echo "Cleaning tails directory..."
    if [[ -d "$TAILS_PATH" ]]; then
        rm -rf "$TAILS_PATH"/*
        log_success "Tails directory cleaned"
    else
        log_error "Tails directory not found: $TAILS_PATH"
    fi

    echo "All services stopped successfully!"
}

case "$1" in
    up)
        start_network
        ;;
    down)
        stop_network
        ;;
    restart)
        stop_network
        start_network
        ;;
    *)
        echo "Usage: $0 {up|down|restart}"
        ;;
esac
