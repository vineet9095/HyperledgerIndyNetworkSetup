#!/usr/bin/env bash
set -euo pipefail

# ==========================================================
# TruSSI Indy Network Bootstrap — Modular Version
# ==========================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source all utilities
source "$SCRIPT_DIR/config/network_config.sh"
source "$SCRIPT_DIR/scripts/common/logger.sh"
source "$SCRIPT_DIR/validation.sh"

main() {
    log_header "TruSSI Indy Bootstrap — Modular Version"
    log_info "Network: $NETWORK_NAME | Nodes: $NUM_NODES"
    log_info "Root Directory: $ROOT_DIR"
    
    # Display configuration
    show_config
    echo ""
    
    # Validate environment first
    if ! validate_environment; then
        log_error "Environment validation failed. Please fix the issues above."
        exit 1
    fi
    
    # Define execution sequence
    local scripts=(
        "01_setup_directories.sh"
        "03_setup_nodes.sh"
        "04_generate_compose.sh"
        "05_start_network.sh"
    )
    
    # Execute each script in sequence
    local failed_script=""
    
    for script in "${scripts[@]}"; do
        log_header "Executing: $script"
        
        if "$SCRIPT_DIR/$script"; then
            log_success "Completed: $script"
            echo ""
        else
            log_error "Failed: $script"
            failed_script="$script"
            break
        fi
    done
    
    if [[ -n "$failed_script" ]]; then
        log_error "Bootstrap failed at: $failed_script"
        log_info "Check the logs above for details"
        exit 1
    else
        log_success "====================================================="
        log_success "  Bootstrap completed successfully!"
        log_success "  Indy Network: $NETWORK_NAME"
        log_success "  Nodes: $NUM_NODES"
        log_success "====================================================="
        echo ""
        log_info "Next steps:"
        echo "  1. Check container status: docker-compose ps"
        echo "  2. View node logs: docker-compose logs node1"
        echo "  3. Access CLI: docker-compose exec indy_cli bash"
        echo "  4. Stop network: docker-compose down"
        echo ""
    fi
}

# Helper function to show available commands
show_usage() {
    echo "Usage: $0 [command]"
    echo ""
    echo "Commands:"
    echo "  bootstrap    Run full bootstrap process (default)"
    echo "  directories  Setup directories only"
    echo "  genesis      Generate genesis files only"
    echo "  nodes        Setup nodes only"
    echo "  compose      Generate docker-compose only"
    echo "  start        Start network only"
    echo "  validate     Validate environment only"
    echo "  help         Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 bootstrap    # Full setup"
    echo "  $0 genesis      # Regenerate genesis files"
    echo "  $0 start        # Start existing network"
}

# Parse command line arguments
case "${1:-bootstrap}" in
    "bootstrap")
        main
        ;;
    "directories")
        "$SCRIPT_DIR/scripts/01_setup_directories.sh"
        ;;
    "nodes")
        "$SCRIPT_DIR/scripts/03_setup_nodes.sh"
        ;;
    "compose")
        "$SCRIPT_DIR/scripts/04_generate_compose.sh"
        ;;
    "start")
        "$SCRIPT_DIR/scripts/05_start_network.sh"
        ;;
    "validate")
        validate_environment
        ;;
    "help"|"-h"|"--help")
        show_usage
        ;;
    *)
        log_error "Unknown command: $1"
        show_usage
        exit 1
        ;;
esac
