#!/bin/bash
set -e

# Validate required environment variables
: "${ISSUER_WALLET_KEY:?ISSUER_WALLET_KEY is not set. Check your .env file.}"
: "${ISSUER_ADMIN_API_KEY:?ISSUER_ADMIN_API_KEY is not set. Check your .env file.}"
: "${ISSUER_JWT_SECRET:?ISSUER_JWT_SECRET is not set. Check your .env file.}"
: "${POSTGRES_USER:?POSTGRES_USER is not set. Check your .env file.}"
: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is not set. Check your .env file.}"

aca-py start \
  --inbound-transport http 0.0.0.0 8030 \
  --outbound-transport http \
  --admin 0.0.0.0 8031 \
  --admin-insecure-mode \
  --genesis-file /home/indy/genesis/pool_transactions_genesis \
  --wallet-type askar \
  --wallet-name issuer_wallet \
  --wallet-key "${ISSUER_WALLET_KEY}" \
  --wallet-storage-type postgres_storage \
  --wallet-storage-config "{\"url\":\"postgres:5432\",\"max_connections\":5}" \
  --wallet-storage-creds "{\"account\":\"${POSTGRES_USER}\",\"password\":\"${POSTGRES_PASSWORD}\",\"admin_account\":\"${POSTGRES_USER}\",\"admin_password\":\"${POSTGRES_PASSWORD}\"}" \
  --auto-provision \
  --endpoint http://issuer-agent:8030 \
  --tails-server-base-url http://tails-server:6543 \
  --multitenant \
  --multitenant-admin \
  --jwt-secret "${ISSUER_JWT_SECRET}" \
  --log-level INFO \
  --auto-accept-invites \
  --auto-accept-requests \
  --auto-respond-credential-request \
  --auto-store-credential \
  --emit-new-didcomm-mime-type \
  --plugin oid4vc

  # --admin-api-key "${ISSUER_ADMIN_API_KEY}" \ Replace Of --admin-insecure-mode