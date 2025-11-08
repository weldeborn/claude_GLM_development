#!/bin/bash

set -euo pipefail

# ========================
#       Define Constants
# ========================
readonly SCRIPT_NAME=$(basename "$0")
readonly NODE_MIN_VERSION=18
readonly NODE_INSTALL_VERSION=22
readonly NVM_VERSION="v0.40.3"
readonly CLAUDE_PACKAGE="@anthropic-ai/claude-code"
readonly CONFIG_DIR="$HOME/.claude"
readonly CONFIG_FILE="$CONFIG_DIR/settings.json"
readonly API_BASE_URL="https://api.z.ai/api/anthropic"
readonly API_KEY_URL="https://z.ai/manage-apikey/apikey-list"
readonly API_TIMEOUT_MS=3000000

# Remove hardcoded API key for security - get from environment or prompt
readonly API_KEY="${API_KEY:-}"

# ========================
#       Functions
# ========================

log_info() {
    echo "🔹 $*"
}

log_success() {
    echo "✅ $*"
}

log_error() {
    echo "❌ $*" >&2
}

ensure_dir_exists() {
    local dir="$1"
    if [[ ! -d "$dir" ]]; then
        mkdir -p "$dir" || {
            log_error "Failed to create directory: $dir"
            exit 1
        }
        chmod 700 "$dir" || log_error "Failed to set secure permissions on: $dir"
    fi
}

validate_api_key() {
    local key="$1"
    if [[ ! "$key" =~ ^[a-zA-Z0-9]{32,}\.[a-zA-Z0-9_-]{20,}$ ]]; then
        log_error "Invalid API key format. Expected: key.identifier"
        return 1
    fi
}

validate_input() {
    local input="$1"
    local name="$2"
    if [[ -z "$input" || "$input" =~ [[:space:]] ]]; then
        log_error "$name cannot be empty or contain whitespace"
        return 1
    fi
}

secure_download() {
    local url="$1"
    local output="$2"
    local description="$3"

    log_info "Downloading $description..."

    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 30 --connect-timeout 10 -o "$output" "$url" || {
            log_error "Failed to download $description"
            return 1
        }
    elif command -v wget >/dev/null 2>&1; then
        wget --timeout=30 --tries=3 -O "$output" "$url" || {
            log_error "Failed to download $description"
            return 1
        }
    else
        log_error "Neither curl nor wget is available"
        return 1
    fi
}

# ========================
#     Node.js Installation
# ========================

install_nodejs() {
    local platform
    platform=$(uname -s)

    case "$platform" in
        Linux|Darwin)
            log_info "Installing Node.js on $platform..."

            # Install nvm securely
            local nvm_install_script="$HOME/.nvm_install.sh"
            if ! secure_download "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" \
                               "$nvm_install_script" "nvm installer"; then
                return 1
            fi

            # Verify script content before execution
            if ! grep -q "NVM_DIR" "$nvm_install_script"; then
                log_error "Downloaded nvm installer appears to be corrupted"
                rm -f "$nvm_install_script"
                return 1
            fi

            log_info "Installing nvm ($NVM_VERSION)..."
            bash "$nvm_install_script" || {
                log_error "Failed to install nvm"
                rm -f "$nvm_install_script"
                return 1
            }
            rm -f "$nvm_install_script"

            # Load nvm
            log_info "Loading nvm environment..."
            if [[ -f "$HOME/.nvm/nvm.sh" ]]; then
                # shellcheck source=/dev/null
                \. "$HOME/.nvm/nvm.sh"
            else
                log_error "nvm.sh not found after installation"
                return 1
            fi

            # Install Node.js
            log_info "Installing Node.js $NODE_INSTALL_VERSION..."
            nvm install "$NODE_INSTALL_VERSION" || {
                log_error "Failed to install Node.js"
                return 1
            }

            # Verify installation
            if ! command -v node >/dev/null 2>&1; then
                log_error "Node.js installation failed"
                return 1
            fi

            log_success "Node.js installed: $(node -v)"
            log_success "npm version: $(npm -v)"
            ;;
        *)
            log_error "Unsupported platform: $platform"
            return 1
            ;;
    esac
}

# ========================
#     Node.js Check
# ========================

check_nodejs() {
    if command -v node >/dev/null 2>&1; then
        local current_version
        current_version=$(node -v | sed 's/v//')
        local major_version
        major_version=$(echo "$current_version" | cut -d. -f1)

        if [[ "$major_version" -ge "$NODE_MIN_VERSION" ]]; then
            log_success "Node.js is already installed: v$current_version"
            return 0
        else
            log_info "Node.js v$current_version is installed but version < $NODE_MIN_VERSION. Upgrading..."
            install_nodejs || return 1
        fi
    else
        log_info "Node.js not found. Installing..."
        install_nodejs || return 1
    fi
}

# ========================
#     Claude Code Installation
# ========================

install_claude_code() {
    if command -v claude >/dev/null 2>&1; then
        local version
        version=$(claude --version 2>/dev/null || echo "unknown")
        log_success "Claude Code is already installed: $version"
    else
        log_info "Installing Claude Code..."

        # Ensure npm is available and up to date
        if ! command -v npm >/dev/null 2>&1; then
            log_error "npm is not available"
            return 1
        fi

        # Install with security options
        npm install -g --audit=false --fund=false "$CLAUDE_PACKAGE" || {
            log_error "Failed to install claude-code"
            return 1
        }
        log_success "Claude Code installed successfully"
    fi
}

configure_claude_json() {
    local claude_json_file="$HOME/.claude.json"
    local temp_file
    temp_file=$(mktemp) || {
        log_error "Failed to create temporary file"
        return 1
    }

    node --eval "
        const os = require('os');
        const fs = require('fs');
        const path = require('path');

        const homeDir = os.homedir();
        const filePath = path.join(homeDir, '.claude.json');
        let content = {};

        if (fs.existsSync(filePath)) {
            try {
                content = JSON.parse(fs.readFileSync(filePath, 'utf-8'));
            } catch (e) {
                console.error('Error reading existing .claude.json:', e.message);
                process.exit(1);
            }
        }

        content.hasCompletedOnboarding = true;
        fs.writeFileSync(filePath, JSON.stringify(content, null, 2), 'utf-8');
    " || {
        log_error "Failed to configure .claude.json"
        rm -f "$temp_file"
        return 1
    }

    rm -f "$temp_file"
    # Set secure permissions
    chmod 600 "$claude_json_file" 2>/dev/null || true
}

# ========================
#     API Key Configuration
# ========================

configure_claude() {
    log_info "Configuring Claude Code..."
    echo "   You can get your API key from: $API_KEY_URL"

    local api_key="$API_KEY"

    # Prompt for API key if not provided via environment
    if [[ -z "$api_key" ]]; then
        # Use secure input if available, otherwise regular input
        if command -v read >/dev/null 2>&1; then
            read -r -s -p "🔑 Please enter your Z.AI API key: " api_key
            echo
        else
            echo "🔑 Please enter your Z.AI API key:"
            read -r api_key
        fi
    fi

    # Validate API key
    if ! validate_input "$api_key" "API key"; then
        return 1
    fi

    if ! validate_api_key "$api_key"; then
        log_info "Continuing with provided API key (format validation skipped)"
    fi

    ensure_dir_exists "$CONFIG_DIR"

    # Write settings.json with proper error handling
    local temp_config
    temp_config=$(mktemp) || {
        log_error "Failed to create temporary config file"
        return 1
    }

    node --eval "
        const os = require('os');
        const fs = require('fs');
        const path = require('path');

        const homeDir = os.homedir();
        const filePath = path.join(homeDir, '.claude', 'settings.json');
        const apiKey = '$api_key';

        let content = {};
        if (fs.existsSync(filePath)) {
            try {
                content = JSON.parse(fs.readFileSync(filePath, 'utf-8'));
            } catch (e) {
                console.error('Error reading existing settings:', e.message);
                process.exit(1);
            }
        }

        content.env = {
            ...content.env,
            ANTHROPIC_AUTH_TOKEN: apiKey,
            ANTHROPIC_BASE_URL: '$API_BASE_URL',
            API_TIMEOUT_MS: '$API_TIMEOUT_MS',
            ANTHROPIC_DEFAULT_OPUS_MODEL: 'GLM-4.6',
            ANTHROPIC_DEFAULT_SONNET_MODEL: 'GLM-4.6',
            ANTHROPIC_DEFAULT_HAIKU_MODEL: 'GLM-4.5-Air',
            CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC: 1
        };

        fs.writeFileSync('$temp_config', JSON.stringify(content, null, 2), 'utf-8');
    " || {
        log_error "Failed to generate settings configuration"
        rm -f "$temp_config"
        return 1
    }

    # Verify the generated config before moving it
    if [[ ! -s "$temp_config" ]]; then
        log_error "Generated settings file is empty"
        rm -f "$temp_config"
        return 1
    fi

    mv "$temp_config" "$CONFIG_FILE" || {
        log_error "Failed to move settings file to final location"
        rm -f "$temp_config"
        return 1
    }

    # Set secure permissions
    chmod 600 "$CONFIG_FILE" || log_error "Failed to set secure permissions on settings file"

    log_success "Claude Code configured successfully"
}

# ========================
#        Main
# ========================

# Cleanup function to remove temporary files
cleanup() {
    local temp_files=("$HOME/.nvm_install.sh" "/tmp/nvm_install_*" "/tmp/claude_config_*")
    for file in "${temp_files[@]}"; do
        if [[ -f "$file" ]]; then
            rm -f "$file" 2>/dev/null || true
        fi
        if [[ -d "$file" ]]; then
            rm -rf "$file" 2>/dev/null || true
        fi
    done
}

# Set up signal handlers for cleanup
trap cleanup EXIT
trap cleanup INT
trap cleanup TERM

main() {
    echo "🚀 Starting $SCRIPT_NAME"

    # Check prerequisites
    if ! command -v node >/dev/null 2>&1 && ! command -v npm >/dev/null 2>&1 && ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        log_error "Neither node, npm, curl, nor wget is available. Please install one of these tools first."
        return 1
    fi

    # Run installation steps with error handling
    check_nodejs || return 1
    install_claude_code || return 1
    configure_claude_json || return 1
    configure_claude || return 1

    echo ""
    log_success "🎉 Installation completed successfully!"
    echo ""
    echo "🚀 You can now start using Claude Code with:"
    echo "   claude"
    echo ""
    echo "💡 Pro tip: Set the API_KEY environment variable for future automated installs:"
    echo "   export API_KEY=\"your-api-key-here\""
}

# Only run main if script is executed directly (not sourced)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
