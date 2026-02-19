#!/bin/bash
set -e

aca-py start \
  --inbound-transport http 0.0.0.0 8040 \
  --outbound-transport http \
  --admin 0.0.0.0 8041 \
  --admin-insecure-mode \
  --genesis-file /home/indy/genesis/pool_transactions_genesis \
  --wallet-type askar \
  --wallet-name vineet \
  --wallet-key Vineet123 \
  --auto-provision \
  --endpoint http://holder-agent:8040 \
  --multitenant \
  --multitenant-admin \
  --jwt-secret "MyVeryStrongJWTSecretKey1234567890" \
  --log-level INFO \
  --auto-accept-invites \
  --auto-accept-requests \
  --auto-ping-connection \
  --auto-respond-credential-offer \
  --auto-respond-credential-request \
  --auto-store-credential