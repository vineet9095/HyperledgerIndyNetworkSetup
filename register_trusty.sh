#!/bin/bash

# Name of the Docker container running the Indy CLI
CONTAINER_NAME="indy_cli"

# Check if the container is running
if ! docker ps --format '{{.Names}}' | grep -q "^$CONTAINER_NAME\$"; then
    echo "Container '$CONTAINER_NAME' is not running. Please start the network first."
    exit 1
fi

echo "Running Indy CLI setup inside container '$CONTAINER_NAME'..."

# Run the setup commands inside indy-cli
docker exec -i $CONTAINER_NAME indy-cli << 'EOF'
pool create mycustompool gen_txn_file=/var/lib/indy/genesis/indy4/indy4/pool_transactions_genesis
pool connect mycustompool
wallet create mywallet key=123
wallet open mywallet key=123
wallet list
did import /var/lib/indy/genesis/indy4/indy4/trustee_dids.json
did use GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL
ledger nym did=GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL verkey=CYM1dgJMTcrk27xs3fRzwjUDBviMnKapuwYuRnWai7jU role=TRUSTEE
exit
EOF

echo "Setup complete. Dropping into interactive Indy CLI shell..."
