"""
Indy Node Configuration
"""

import os

# Network Configuration
NETWORK_NAME = 'indy4'

# Directory Configuration
LOG_DIR = '/var/lib/indy/log'
LEDGER_DIR = '/var/lib/indy/ledger'
KEYS_DIR = '/var/lib/indy/keys'
BACKUP_DIR = '/var/lib/indy/backup'
GENESIS_DIR = '/var/lib/indy/genesis/indy4'
PLUGINS_DIR = '/var/lib/indy/plugins'
NODE_INFO_DIR = '/var/lib/indy/node-info'
CLI_BASE_DIR = '/var/lib/indy/cli'

# Node Configuration
NODE_IP = os.environ.get('INDY_NODE_IP', '127.0.0.1')
NODE_PORT = int(os.environ.get('NODE_PORT', 9701))
CLIENT_IP = os.environ.get('INDY_CLIENT_IP', '127.0.0.1')
CLIENT_PORT = int(os.environ.get('CLIENT_PORT', 9801))

# Logging Configuration
LOG_LEVEL = os.environ.get('INDY_LOG_LEVEL', 'INFO')

# Plugin Configuration
ENABLED_PLUGINS = []
