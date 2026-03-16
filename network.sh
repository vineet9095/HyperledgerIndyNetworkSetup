#!/bin/bash
set -e

# Load environment variables from .env
if [[ -f "$(dirname "$0")/.env" ]]; then
    set -a
    # shellcheck disable=SC1091
    source "$(dirname "$0")/.env"
    set +a
else
    echo "ERROR: .env file not found. Copy .env.example to .env and fill in your secrets."
    exit 1
fi

# Base Paths (Current directory is considered as BASE)
BASE_PATH="$(cd "$(dirname "$0")" && pwd)"
ISSUER_PATH="$BASE_PATH/agents/aca-py/issuer"
HOLDER_PATH="$BASE_PATH/agents/aca-py/holder"
VERIFIER_PATH="$BASE_PATH/agents/aca-py/verifier"
LEDGER_PATH="$BASE_PATH/data/ledger"
TAILS_PATH="$BASE_PATH/agents/aca-py/data/tails"
TAILS_SERVER_SRC="$BASE_PATH/agents/aca-py/indy-tails-server"

log_success() {
    echo -e "\e[32m✔ $1\e[0m"
}

log_error() {
    echo -e "\e[31m✘ $1\e[0m"
}

check_env_secrets() {
    local missing=0
    for var in POSTGRES_PASSWORD ISSUER_WALLET_KEY ISSUER_ADMIN_API_KEY \
               HOLDER_WALLET_KEY HOLDER_ADMIN_API_KEY HOLDER_JWT_SECRET \
               VERIFIER_WALLET_KEY VERIFIER_ADMIN_API_KEY; do
        if [[ "${!var}" == *"CHANGE_ME"* ]] || [[ -z "${!var}" ]]; then
            log_error "Secret not configured: $var (check your .env file)"
            missing=1
        fi
    done
    if [[ $missing -eq 1 ]]; then
        echo "Set all required secrets in .env before starting the network."
        exit 1
    fi
}

start_network() {
    echo "Checking secrets configuration..."
    check_env_secrets

    echo "Starting Indy Network..."
    cd "$BASE_PATH" || exit

    local compose_file="$BASE_PATH/docker-compose.yml"

    if [[ ! -f "$compose_file" ]]; then
        log_error "Docker compose file not found: $compose_file"
        echo "Run Create docker-compose.yml first to generate the compose file based on your .env configuration."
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

    echo "Waiting for Indy nodes to initialize..."
    sleep 12

    echo "Checking Indy Tails Server Image..."

    if [[ -n "$(docker images -q local-tails-server 2>/dev/null)" ]]; then
        log_success "Tails Server image already exists — skipping build"
    else
        echo "Building Indy Tails Server..."
        if [[ ! -d "$TAILS_SERVER_SRC" ]]; then
            log_error "Tails Server source not found at: $TAILS_SERVER_SRC"
            return 1
        fi
        cd "$TAILS_SERVER_SRC" || exit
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
        LAST_FOLDER="$node/indy4/data/$(basename "$node")"

        if [[ -d "$LAST_FOLDER" ]]; then
            echo "Deleting $LAST_FOLDER ..."
            rm -rf "$LAST_FOLDER"
        else
            echo "No folder found: $LAST_FOLDER"
        fi
    done

    echo "Cleaning node logs..."
    find "${BASE_PATH:?}/data/logs" -name "*.log" -type f -delete 2>/dev/null || true
    log_success "Node log files cleared"

    echo "Cleaning PostgreSQL data..."
    if [[ -d "$BASE_PATH/data/postgres" ]]; then
        rm -rf "${BASE_PATH:?}/data/postgres"/*
        log_success "PostgreSQL data cleared"
    fi

    echo "Cleaning tails directory..."
    if [[ -d "$TAILS_PATH" ]]; then
        rm -rf "${TAILS_PATH:?}"/*
        log_success "Tails directory cleaned"
    else
        echo "Tails directory not found: $TAILS_PATH (skipping)"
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
        exit 1
        ;;
esac
