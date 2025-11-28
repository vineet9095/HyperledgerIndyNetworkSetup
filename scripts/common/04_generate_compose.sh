#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../../" && pwd)"

source "$SCRIPT_DIR/logger.sh"
source "$SCRIPT_DIR/validation.sh"
source "$ROOT_DIR/config/network_config.sh"

generate_docker_compose() {
    log_header "Generating Docker Compose Configuration"

    local compose_file="$ROOT_DIR/docker-compose.yml"
    local template_file="$ROOT_DIR/templates/docker-compose-template.yml"

    if [[ ! -f "$template_file" ]]; then
        log_error "Template file not found: $template_file"
        return 1
    fi

    local cli_ip="${BASE_SUBNET}50"
    local subnet="${BASE_SUBNET}0"

    local temp_script
    temp_script=$(mktemp)

    cat > "$temp_script" << 'PYSCRIPT'
import os
from jinja2 import Template

template_file = os.environ["TEMPLATE_FILE"]
compose_file = os.environ["COMPOSE_FILE"]
network_name = os.environ["NETWORK_NAME"]
num_nodes = int(os.environ["NUM_NODES"])
base_subnet = os.environ["BASE_SUBNET"]
start_ip = int(os.environ["START_IP"])
cli_ip = os.environ["CLI_IP"]
subnet = os.environ["SUBNET"]

# Build list of node metadata for Jinja2
nodes = []
for i in range(1, num_nodes + 1):
    nodes.append({
        "name": f"node{i}",
        "ip": f"{base_subnet}{start_ip + i - 1}",
        "node_port": 9700 + i,
        "client_port": 9800 + i
    })

# Render template
with open(template_file) as f:
    template = Template(f.read())

rendered = template.render(
    nodes=nodes,
    subnet=subnet,
    network_name=network_name,
    cli_ip=cli_ip
)

# Write docker-compose.yml
with open(compose_file, "w") as f:
    f.write(rendered)

print(f"Generated docker-compose.yml with {num_nodes} nodes")
PYSCRIPT

    TEMPLATE_FILE="$template_file" \
    COMPOSE_FILE="$compose_file" \
    NETWORK_NAME="$NETWORK_NAME" \
    NUM_NODES="$NUM_NODES" \
    BASE_SUBNET="$BASE_SUBNET" \
    START_IP="$START_IP" \
    CLI_IP="$cli_ip" \
    SUBNET="$subnet" \
    python3 "$temp_script"

    rm -f "$temp_script"

    log_success "docker-compose.yml generated successfully"
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    validate_environment || exit 1
    generate_docker_compose
fi