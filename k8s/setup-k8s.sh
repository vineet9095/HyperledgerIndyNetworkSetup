#!/usr/bin/env bash
# =============================================================================
# TruSSINet — Kubernetes Setup Script
#
# Run this ONCE before first deploy. It:
#   1. Validates prerequisites (minikube, kubectl, .env)
#   2. Patches genesis files (replaces Docker subnet IPs → Minikube IP)
#   3. Creates the genesis-files ConfigMap in Kubernetes
#   4. Creates the trussinet-secrets Secret from your .env
#   5. Builds all local Docker images inside Minikube's daemon
#
# Usage: ./k8s/setup-k8s.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log_info()    { echo -e "${BLUE}[INFO]${NC}    $1"; }
log_success() { echo -e "${GREEN}[OK]${NC}      $1"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}    $1"; }
log_error()   { echo -e "${RED}[ERROR]${NC}   $1" >&2; }
die()         { log_error "$1"; exit 1; }

# ---------------------------------------------------------------------------
# 1. Prerequisite checks
# ---------------------------------------------------------------------------
check_prerequisites() {
    log_info "Checking prerequisites..."

    command -v minikube >/dev/null 2>&1 || die "minikube not found. Install from https://minikube.sigs.k8s.io"
    command -v kubectl  >/dev/null 2>&1 || die "kubectl not found."
    command -v docker   >/dev/null 2>&1 || die "docker not found."
    command -v sed      >/dev/null 2>&1 || die "sed not found."

    minikube status --format='{{.Host}}' 2>/dev/null | grep -q "Running" \
        || die "Minikube is not running. Start with: minikube start"

    [[ -f "$ROOT_DIR/.env" ]] || die ".env not found. Copy .env.example → .env and fill in secrets."
    grep -q "CHANGE_ME" "$ROOT_DIR/.env" && die "Some .env values are still CHANGE_ME. Fill them in first."

    [[ -f "$ROOT_DIR/data/genesis/indy4/pool_transactions_genesis" ]] \
        || die "Genesis files not found. Run ./setup.sh first to generate them."

    log_success "All prerequisites met."
}

# ---------------------------------------------------------------------------
# 2. Patch genesis files — replace Docker subnet IPs with Minikube host IP
# ---------------------------------------------------------------------------
patch_genesis() {
    MINIKUBE_IP="$(minikube ip)"
    log_info "Minikube IP: ${MINIKUBE_IP}"

    GENESIS_SRC="$ROOT_DIR/data/genesis/indy4"
    GENESIS_K8S="$ROOT_DIR/k8s/.genesis-k8s"
    mkdir -p "$GENESIS_K8S"

    log_info "Patching pool_transactions_genesis (172.50.0.x → ${MINIKUBE_IP})..."

    sed \
        -e "s/172\.50\.0\.11/${MINIKUBE_IP}/g" \
        -e "s/172\.50\.0\.12/${MINIKUBE_IP}/g" \
        -e "s/172\.50\.0\.13/${MINIKUBE_IP}/g" \
        -e "s/172\.50\.0\.14/${MINIKUBE_IP}/g" \
        "$GENESIS_SRC/pool_transactions_genesis" \
        > "$GENESIS_K8S/pool_transactions_genesis"

    # Domain genesis has no IPs — copy as-is
    cp "$GENESIS_SRC/domain_transactions_genesis" "$GENESIS_K8S/domain_transactions_genesis"

    log_success "Genesis files patched → $GENESIS_K8S"
}

# ---------------------------------------------------------------------------
# 3. Create / update the genesis-files ConfigMap
# ---------------------------------------------------------------------------
create_genesis_configmap() {
    GENESIS_K8S="$ROOT_DIR/k8s/.genesis-k8s"

    log_info "Creating namespace trussinet (if not exists)..."
    kubectl apply -f "$SCRIPT_DIR/00-namespace.yaml"

    log_info "Creating genesis-files ConfigMap..."
    kubectl create configmap genesis-files \
        --namespace trussinet \
        --from-file=pool_transactions_genesis="$GENESIS_K8S/pool_transactions_genesis" \
        --from-file=domain_transactions_genesis="$GENESIS_K8S/domain_transactions_genesis" \
        --dry-run=client -o yaml \
        | kubectl apply -f -

    log_success "genesis-files ConfigMap applied."
}

# ---------------------------------------------------------------------------
# 4. Create Kubernetes Secret from .env
# ---------------------------------------------------------------------------
create_secret() {
    log_info "Reading .env and creating trussinet-secrets Secret..."

    # Source .env to get variable values
    set -a
    # shellcheck disable=SC1091
    source "$ROOT_DIR/.env"
    set +a

    kubectl create secret generic trussinet-secrets \
        --namespace trussinet \
        --from-literal=POSTGRES_USER="${POSTGRES_USER}" \
        --from-literal=POSTGRES_PASSWORD="${POSTGRES_PASSWORD}" \
        --from-literal=POSTGRES_DB="${POSTGRES_DB}" \
        --from-literal=ISSUER_WALLET_KEY="${ISSUER_WALLET_KEY}" \
        --from-literal=ISSUER_ADMIN_API_KEY="${ISSUER_ADMIN_API_KEY}" \
        --from-literal=HOLDER_WALLET_KEY="${HOLDER_WALLET_KEY}" \
        --from-literal=HOLDER_ADMIN_API_KEY="${HOLDER_ADMIN_API_KEY}" \
        --from-literal=HOLDER_JWT_SECRET="${HOLDER_JWT_SECRET}" \
        --from-literal=VERIFIER_WALLET_KEY="${VERIFIER_WALLET_KEY}" \
        --from-literal=VERIFIER_ADMIN_API_KEY="${VERIFIER_ADMIN_API_KEY}" \
        --from-literal=PGADMIN_DEFAULT_EMAIL="${PGADMIN_DEFAULT_EMAIL}" \
        --from-literal=PGADMIN_DEFAULT_PASSWORD="${PGADMIN_DEFAULT_PASSWORD}" \
        --from-literal=INDY_LOG_LEVEL="${INDY_LOG_LEVEL:-INFO}" \
        --dry-run=client -o yaml \
        | kubectl apply -f -

    log_success "trussinet-secrets Secret applied."
}

# ---------------------------------------------------------------------------
# 5. Build Docker images inside Minikube's daemon
# ---------------------------------------------------------------------------
build_images() {
    log_info "Switching Docker context to Minikube daemon..."
    eval "$(minikube docker-env)"

    # VON Network Ledger Explorer
    if [[ -d "$ROOT_DIR/images/von-network" ]]; then
        log_info "Building von-network-explorer..."
        docker build -t von-network-explorer "$ROOT_DIR/images/von-network"
        log_success "von-network-explorer built."
    else
        log_warn "images/von-network not found — skipping von-network-explorer build."
    fi

    # Tails Server
    TAILS_SRC="$ROOT_DIR/agents/aca-py/indy-tails-server"
    if [[ -d "$TAILS_SRC" ]]; then
        log_info "Building local-tails-server..."
        docker build -t local-tails-server -f "$TAILS_SRC/docker/Dockerfile.tails-server" "$TAILS_SRC"
        log_success "local-tails-server built."
    else
        log_warn "$TAILS_SRC not found — skipping tails-server build."
        log_warn "Clone the repo: cd agents/aca-py && git clone https://github.com/bcgov/indy-tails-server.git indy-tails-server"
    fi

    # ACA-Py Agent images
    log_info "Building issuer-agent..."
    docker build -t issuer-agent "$ROOT_DIR/agents/aca-py/issuer"
    log_success "issuer-agent built."

    log_info "Building holder-agent..."
    docker build -t holder-agent "$ROOT_DIR/agents/aca-py/holder"
    log_success "holder-agent built."

    log_info "Building verifier-agent..."
    docker build -t verifier-agent "$ROOT_DIR/agents/aca-py/verifier"
    log_success "verifier-agent built."

    # Reset Docker context back to host
    eval "$(minikube docker-env --unset)"
    log_success "All images built in Minikube daemon."
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    echo ""
    echo -e "${BLUE}============================================================${NC}"
    echo -e "${BLUE}  TruSSINet — Kubernetes Setup${NC}"
    echo -e "${BLUE}============================================================${NC}"
    echo ""

    check_prerequisites
    patch_genesis
    create_genesis_configmap
    create_secret
    build_images

    echo ""
    log_success "Setup complete!"
    echo ""
    echo "  Next step — deploy everything:"
    echo "    ./k8s/deploy.sh"
    echo ""
}

main "$@"
