#!/bin/bash
# =============================================================================
# TruSSINet — Register Trustee via Indy CLI (Kubernetes version)
# Equivalent of register_trusty.sh but uses kubectl exec instead of docker exec
# =============================================================================
set -e

NAMESPACE="trussinet"
DEPLOY="deploy/indy-cli"
GENESIS_PATH="/var/lib/indy/genesis/indy4/pool_transactions_genesis"
TRUSTEE_JSON_HOST="$(cd "$(dirname "$0")" && pwd)/data/genesis/indy4/trustee_dids.json"
TRUSTEE_JSON_POD="/tmp/trustee_dids.json"

# ---------------------------------------------------------------------------
# Check indy-cli pod is running
# ---------------------------------------------------------------------------
if ! kubectl get deploy indy-cli -n "$NAMESPACE" &>/dev/null; then
    echo "ERROR: indy-cli deployment not found in namespace '$NAMESPACE'."
    echo "       Run: ./k8s/deploy.sh up"
    exit 1
fi

POD=$(kubectl get pod -n "$NAMESPACE" -l app=indy-cli -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [[ -z "$POD" ]]; then
    echo "ERROR: No indy-cli pod is running."
    exit 1
fi
echo "[INFO] Using pod: $POD"

# ---------------------------------------------------------------------------
# Copy trustee_dids.json into the pod
# ---------------------------------------------------------------------------
echo "[INFO] Copying trustee_dids.json into pod..."
kubectl cp "$TRUSTEE_JSON_HOST" "$NAMESPACE/$POD:$TRUSTEE_JSON_POD"
echo "[INFO] Copied to $TRUSTEE_JSON_POD"

# ---------------------------------------------------------------------------
# Run Indy CLI commands inside the pod
# ---------------------------------------------------------------------------
echo "[INFO] Running Indy CLI setup..."

kubectl exec -i -n "$NAMESPACE" "$POD" -- indy-cli << EOF
pool create mycustompool gen_txn_file=${GENESIS_PATH}
pool connect mycustompool
wallet create mywallet key=123
wallet open mywallet key=123
wallet list
did import ${TRUSTEE_JSON_POD}
did use GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL
ledger nym did=GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL verkey=CYM1dgJMTcrk27xs3fRzwjUDBviMnKapuwYuRnWai7jU role=TRUSTEE
exit
EOF

echo ""
echo "[OK] Trustee registration complete."
echo ""
echo "To drop into an interactive Indy CLI session:"
echo "  kubectl exec -it -n $NAMESPACE $POD -- indy-cli"
