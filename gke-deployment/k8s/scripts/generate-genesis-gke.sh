#!/bin/bash
# Generate Indy genesis files using the 4 static GKE LoadBalancer IPs.
# Must run BEFORE deploying Indy nodes.
#
# Usage: ./generate-genesis-gke.sh <IP1> <IP2> <IP3> <IP4>
#
# Output: k8s/.genesis-gke/pool_transactions_genesis
#         k8s/.genesis-gke/domain_transactions_genesis

set -euo pipefail

if [ "$#" -ne 4 ]; then
  echo "Usage: $0 <NODE1_IP> <NODE2_IP> <NODE3_IP> <NODE4_IP>"
  exit 1
fi

NODE1_IP="$1"
NODE2_IP="$2"
NODE3_IP="$3"
NODE4_IP="$4"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="$SCRIPT_DIR/../.genesis-gke"
mkdir -p "$OUTPUT_DIR"

echo "Generating genesis files with IPs: $NODE1_IP $NODE2_IP $NODE3_IP $NODE4_IP"

# Use the official indy-node container to generate genesis transactions
docker run --rm \
  -v "$OUTPUT_DIR:/output" \
  -e IPS="$NODE1_IP $NODE2_IP $NODE3_IP $NODE4_IP" \
  ghcr.io/hyperledger/indy-node-container/indy_node:1.2.0-bullseye \
  bash -c '
    IPS_ARRAY=($IPS)
    NODE_COUNT=${#IPS_ARRAY[@]}

    # Generate genesis using indy-plenum tools
    generate_indy_pool_transactions \
      --nodes $NODE_COUNT \
      --clients 0 \
      --ips "${IPS_ARRAY[0]},${IPS_ARRAY[1]},${IPS_ARRAY[2]},${IPS_ARRAY[3]}"

    cp /var/lib/indy/sandbox/pool_transactions_genesis /output/pool_transactions_genesis
    cp /var/lib/indy/sandbox/domain_transactions_genesis /output/domain_transactions_genesis
    echo "Genesis files generated successfully."
  '

echo "Genesis files written to: $OUTPUT_DIR"
echo "  pool_transactions_genesis"
echo "  domain_transactions_genesis"
