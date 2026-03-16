#!/bin/bash

# Register a DID as ENDORSER on TruSSINet ledger
# Usage: ./register_endorser.sh <DID> <VERKEY>
# ./register_endorser.sh QcdPosq8gdwAtT3QwasRcn DsVdDRmW2CQTJdFcjyie6XJhUCSm5H1J63QZaiapcRwn


CONTAINER_NAME="indy_cli"
TRUSTEE_DID="GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL"

# Check arguments
if [ -z "$1" ] || [ -z "$2" ]; then
    echo "Usage: ./register_endorser.sh <DID> <VERKEY>"
    echo ""
    echo "Example:"
    echo "  ./register_endorser.sh 4HMzbDKGXUpywYdahPha8j 2nkiZ3kpGuK8A98Jmojq7Q3wMVFPJXRzTd8MN1brE6wr"
    echo ""
    echo "Get DID & verkey from issuer agent:"
    echo "  curl -X POST http://localhost:8031/wallet/did/create"
    exit 1
fi

ENDORSER_DID="$1"
ENDORSER_VERKEY="$2"

# Check if container is running
if ! docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "Container '$CONTAINER_NAME' is not running. Start network first: ./network.sh up"
    exit 1
fi

echo "Registering DID as ENDORSER on TruSSINet ledger..."
echo "  DID:    $ENDORSER_DID"
echo "  Verkey: $ENDORSER_VERKEY"
echo ""

docker exec -i "$CONTAINER_NAME" indy-cli <<EOF
pool connect mycustompool
wallet open mywallet key=123
did use $TRUSTEE_DID
ledger nym did=$ENDORSER_DID verkey=$ENDORSER_VERKEY role=ENDORSER
EOF

if [ $? -eq 0 ]; then
    echo ""
    echo "ENDORSER registered successfully!"
    echo ""
    echo "Next step - set as public DID on issuer agent:"
    echo "  curl -X POST \"http://localhost:8031/wallet/did/public?did=$ENDORSER_DID\""
else
    echo ""
    echo "Failed to register ENDORSER. Check if pool and wallet were created first:"
    echo "  ./run_indy_cli.sh"
fi
