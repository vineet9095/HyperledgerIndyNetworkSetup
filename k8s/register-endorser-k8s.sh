#!/bin/bash
# =============================================================================
# TruSSINet — Register a DID as ENDORSER (Kubernetes version)
# Usage: ./register-endorser-k8s.sh <DID> <VERKEY>
# Example: ./register-endorser-k8s.sh 5XkrmqhYBg9mbnnBafEUMJ 3UDExgQYbFs9dtmMPHoFPPfRbA1zNJRmqNo4h9amsCNF
#
# Get DID & verkey from issuer agent:
#   curl -X POST http://$(minikube ip):30031/wallet/did/create
# =============================================================================
set -e

NAMESPACE="trussinet"
TRUSTEE_DID="GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL"
GENESIS_PATH="/var/lib/indy/genesis/indy4/pool_transactions_genesis"

# ---------------------------------------------------------------------------
# Validate arguments
# ---------------------------------------------------------------------------
if [[ -z "$1" || -z "$2" ]]; then
    echo "Usage: ./register-endorser-k8s.sh <DID> <VERKEY>"
    echo ""
    echo "Example:"
    echo "  ./register-endorser-k8s.sh 4HMzbDKGXUpywYdahPha8j 2nkiZ3kpGuK8A98Jmojq7Q3wMVFPJXRzTd8MN1brE6wr"
    echo ""
    echo "Get DID & verkey from issuer agent:"
    echo "  curl -X POST http://\$(minikube ip):30031/wallet/did/create"
    exit 1
fi

ENDORSER_DID="$1"
ENDORSER_VERKEY="$2"

# ---------------------------------------------------------------------------
# Check indy-cli pod is running
# ---------------------------------------------------------------------------
POD=$(kubectl get pod -n "$NAMESPACE" -l app=indy-cli -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [[ -z "$POD" ]]; then
    echo "ERROR: No indy-cli pod running in namespace '$NAMESPACE'."
    echo "       Run: ./k8s/deploy.sh up"
    exit 1
fi

echo "[INFO] Using pod: $POD"
echo ""
echo "Registering DID as ENDORSER on TruSSINet ledger..."
echo "  DID:    $ENDORSER_DID"
echo "  Verkey: $ENDORSER_VERKEY"
echo ""

# ---------------------------------------------------------------------------
# Run Indy CLI commands (pool & wallet already created by register-trusty-k8s.sh)
# ---------------------------------------------------------------------------
kubectl exec -i -n "$NAMESPACE" "$POD" -- indy-cli <<EOF
pool connect mycustompool
wallet open mywallet key=123
did use $TRUSTEE_DID
ledger nym did=$ENDORSER_DID verkey=$ENDORSER_VERKEY role=ENDORSER
exit
EOF

MINIKUBE_IP=$(minikube ip 2>/dev/null || echo "192.168.49.2")

echo ""
echo "[OK] ENDORSER registered successfully!"
echo ""
echo "Next steps — set as public DID on issuer agent:"
echo "  curl -X POST \"http://${MINIKUBE_IP}:30031/wallet/did/public?did=${ENDORSER_DID}\""
