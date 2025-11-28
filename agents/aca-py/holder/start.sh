#!/bin/bash
set -e

aca-py start \
  --inbound-transport http 0.0.0.0 8040 \
  --outbound-transport http \
  --admin 0.0.0.0 8041 \
  --admin-insecure-mode \
  --genesis-file /home/indy/genesis/pool_transactions_genesis \
  --wallet-type askar \
  --wallet-name holder_wallet \
  --wallet-key holderkey123 \
  --auto-provision \
  --endpoint http://holder-agent:8040 \
  --log-level INFO \
  --auto-accept-invites \
  --auto-accept-requests \
  --auto-respond-credential-offer \
  --auto-respond-credential-request \
  --auto-respond-presentation-request \
  --auto-store-credential \
  --auto-verify-presentation