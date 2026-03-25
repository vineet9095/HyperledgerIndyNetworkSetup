#!/bin/bash
set -e

# Validate required environment variables
: "${HOLDER_WALLET_KEY:?HOLDER_WALLET_KEY is not set. Check your .env file.}"
: "${HOLDER_ADMIN_API_KEY:?HOLDER_ADMIN_API_KEY is not set. Check your .env file.}"
: "${HOLDER_JWT_SECRET:?HOLDER_JWT_SECRET is not set. Check your .env file.}"
: "${POSTGRES_USER:?POSTGRES_USER is not set. Check your .env file.}"
: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is not set. Check your .env file.}"

aca-py start \
  --inbound-transport http 0.0.0.0 8040 \
  --outbound-transport http \
  --admin 0.0.0.0 8041 \
  --admin-insecure-mode \
  --genesis-file /home/indy/genesis/pool_transactions_genesis \
  --wallet-type askar \
  --wallet-name holder_wallet \
  --wallet-key "${HOLDER_WALLET_KEY}" \
  --wallet-storage-type postgres_storage \
  --wallet-storage-config "{\"url\":\"postgres:5432\",\"max_connections\":5}" \
  --wallet-storage-creds "{\"account\":\"${POSTGRES_USER}\",\"password\":\"${POSTGRES_PASSWORD}\",\"admin_account\":\"${POSTGRES_USER}\",\"admin_password\":\"${POSTGRES_PASSWORD}\"}" \
  --auto-provision \
  --endpoint http://holder-agent:8040 \
  --multitenant \
  --multitenant-admin \
  --jwt-secret "${HOLDER_JWT_SECRET}" \
  --log-level INFO \
  --auto-accept-invites \
  --auto-accept-requests \
  --auto-ping-connection \
  --auto-respond-credential-offer \
  --auto-respond-credential-request \
  --auto-store-credential \
  --emit-new-didcomm-mime-type

  # --admin-api-key "${HOLDER_ADMIN_API_KEY}" \
  # --admin-insecure-mode \ Replace Of -admin-api-key