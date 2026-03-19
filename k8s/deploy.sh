#!/usr/bin/env bash
# =============================================================================
# TruSSINet — Kubernetes Deploy / Teardown Script
#
# Usage:
#   ./k8s/deploy.sh up        Apply all manifests in order
#   ./k8s/deploy.sh down      Delete all resources (keeps PVCs by default)
#   ./k8s/deploy.sh down --purge   Delete everything including PVCs
#   ./k8s/deploy.sh status    Show pod status
#   ./k8s/deploy.sh urls      Show Minikube service URLs
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log_info()    { echo -e "${BLUE}[INFO]${NC}    $1"; }
log_success() { echo -e "${GREEN}[OK]${NC}      $1"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}    $1"; }
log_error()   { echo -e "${RED}[ERROR]${NC}   $1" >&2; }

NAMESPACE="trussinet"

# Ordered list of manifest directories (applied top-to-bottom)
MANIFEST_DIRS=(
    "00-namespace.yaml"
    "02-configmaps"
    "03-storage"
    "04-indy-nodes"
    "05-postgres"
    "06-tails-server"
    "07-agents"
    "08-ledger-explorer"
    "09-pgadmin"
    "10-indy-cli"
)

deploy_up() {
    log_info "Deploying TruSSINet to Kubernetes namespace: ${NAMESPACE}"

    # Verify genesis ConfigMap exists (must run setup-k8s.sh first)
    if ! kubectl get configmap genesis-files -n "$NAMESPACE" &>/dev/null; then
        log_error "genesis-files ConfigMap not found."
        log_error "Run ./k8s/setup-k8s.sh first."
        exit 1
    fi

    for entry in "${MANIFEST_DIRS[@]}"; do
        target="$SCRIPT_DIR/$entry"
        if [[ -f "$target" ]]; then
            log_info "Applying $entry..."
            kubectl apply -f "$target"
        elif [[ -d "$target" ]]; then
            log_info "Applying $entry/..."
            kubectl apply -f "$target/"
        else
            log_warn "$entry not found — skipping."
        fi
    done

    echo ""
    log_success "All manifests applied."
    echo ""
    log_info "Waiting for Indy nodes to be ready (this may take ~60s)..."
    kubectl rollout status statefulset/indy-node1 -n "$NAMESPACE" --timeout=120s || true
    kubectl rollout status statefulset/indy-node2 -n "$NAMESPACE" --timeout=120s || true
    kubectl rollout status statefulset/indy-node3 -n "$NAMESPACE" --timeout=120s || true
    kubectl rollout status statefulset/indy-node4 -n "$NAMESPACE" --timeout=120s || true

    log_info "Waiting for PostgreSQL..."
    kubectl rollout status statefulset/postgres -n "$NAMESPACE" --timeout=60s || true

    log_info "Waiting for Agents..."
    kubectl rollout status deployment/issuer-agent  -n "$NAMESPACE" --timeout=120s || true
    kubectl rollout status deployment/holder-agent  -n "$NAMESPACE" --timeout=120s || true
    kubectl rollout status deployment/verifier-agent -n "$NAMESPACE" --timeout=120s || true

    echo ""
    show_urls
}

deploy_down() {
    local purge="${1:-}"
    log_warn "Tearing down TruSSINet..."

    # Delete in reverse order
    kubectl delete deployment  --all -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete statefulset --all -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete service     --all -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete configmap   --all -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete secret      trussinet-secrets -n "$NAMESPACE" --ignore-not-found=true

    if [[ "$purge" == "--purge" ]]; then
        log_warn "Purging PersistentVolumeClaims..."
        kubectl delete pvc --all -n "$NAMESPACE" --ignore-not-found=true
        log_warn "Deleting namespace..."
        kubectl delete namespace "$NAMESPACE" --ignore-not-found=true
        log_success "Full purge complete."
    else
        log_success "Teardown complete. PVCs preserved (use --purge to remove them)."
    fi
}

show_status() {
    echo ""
    echo -e "${BLUE}=== Pods ===${NC}"
    kubectl get pods -n "$NAMESPACE" -o wide

    echo ""
    echo -e "${BLUE}=== Services ===${NC}"
    kubectl get svc -n "$NAMESPACE"

    echo ""
    echo -e "${BLUE}=== PVCs ===${NC}"
    kubectl get pvc -n "$NAMESPACE"
}

show_urls() {
    MINIKUBE_IP="$(minikube ip)"
    echo ""
    echo -e "${BLUE}============================================================${NC}"
    echo -e "${BLUE}  TruSSINet Service URLs (Minikube: ${MINIKUBE_IP})${NC}"
    echo -e "${BLUE}============================================================${NC}"
    echo ""
    echo "  Ledger Explorer  →  http://${MINIKUBE_IP}:30900"
    echo "  Issuer Admin API →  http://${MINIKUBE_IP}:30031"
    echo "  Holder Admin API →  http://${MINIKUBE_IP}:30041"
    echo "  Verifier Admin   →  http://${MINIKUBE_IP}:30051"
    echo "  Tails Server     →  http://${MINIKUBE_IP}:30543"
    echo "  PgAdmin          →  http://${MINIKUBE_IP}:30500"
    echo ""
    echo "  Indy Client Ports (direct via hostNetwork):"
    echo "    node1 client   →  ${MINIKUBE_IP}:9801"
    echo "    node2 client   →  ${MINIKUBE_IP}:9802"
    echo "    node3 client   →  ${MINIKUBE_IP}:9803"
    echo "    node4 client   →  ${MINIKUBE_IP}:9804"
    echo ""
    echo "  Indy CLI:"
    echo "    kubectl exec -it -n trussinet deploy/indy-cli -- bash"
    echo ""
}

# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------
case "${1:-}" in
    up)
        deploy_up
        ;;
    down)
        deploy_down "${2:-}"
        ;;
    status)
        show_status
        ;;
    urls)
        show_urls
        ;;
    *)
        echo "Usage: $0 {up|down [--purge]|status|urls}"
        exit 1
        ;;
esac
