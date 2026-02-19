#!/bin/bash
set -e

aca-py start \
  --inbound-transport http 0.0.0.0 8050 \
  --outbound-transport http \
  --admin 0.0.0.0 8051 \
  --admin-insecure-mode \
  --genesis-file /home/indy/genesis/pool_transactions_genesis \
  --wallet-type askar \
  --wallet-name verifier_wallet \
  --wallet-key verifierkey123 \
  --auto-provision \
  --endpoint http://verifier-agent:8050 \
  --log-level INFO \
  --auto-accept-invites \
  --auto-accept-requests \
  --auto-respond-presentation-request \
