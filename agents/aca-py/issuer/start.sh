#!/bin/bash
set -e

aca-py start \
  --inbound-transport http 0.0.0.0 8030 \
  --outbound-transport http \
  --admin 0.0.0.0 8031 \
  --admin-insecure-mode \
  --genesis-file /home/indy/genesis/pool_transactions_genesis \
  --wallet-type askar \
  --wallet-name issuer_wallet \
  --wallet-key insecurekey \
  --auto-provision \
  --endpoint http://issuer-agent:8030 \
  --tails-server-base-url http://tails-server:6543 \
  --log-level INFO \
  --auto-accept-invites \
  --auto-accept-requests \
  --auto-respond-credential-offer \
  --auto-respond-credential-request \
  --auto-respond-presentation-request \
  --auto-store-credential \
  --auto-verify-presentation
