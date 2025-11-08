# ========================
#     Multi-stage Build
# ========================
FROM node:20-alpine AS base

# Set build arguments for security and configurability
ARG CLAUDE_CODE_VERSION=latest
ARG GIT_DELTA_VERSION=0.18.2
ARG ZSH_IN_DOCKER_VERSION=1.2.0
ARG TZ=America/Los_Angeles

# Environment variables
ENV TZ="$TZ"
ENV NODE_OPTIONS="--max-old-space-size=4096"
ENV NPM_CONFIG_PREFIX=/usr/local/share/npm-global
ENV PATH=$PATH:/usr/local/share/npm-global/bin
ENV EDITOR=nano
ENV VISUAL=nano
ENV SHELL=/bin/zsh
ENV DEVCONTAINER=true

# ========================
#   Dependencies Stage
# ========================
FROM base AS dependencies

# Install all dependencies in a single layer for better caching
RUN apk add --no-cache \
    # Basic development tools
    less git procps sudo fzf zsh unzip gnupg \
    python3 make cmake build-base \
    # Network and security tools
    iptables ipset iproute2 bind-tools jq curl wget bash \
    # Graphics libraries (if needed)
    mesa-dev glu-dev glfw-dev glew-dev \
    # Node.js and npm
    nodejs npm \
    # Editors
    nano vim \
    # Cleanup
    && rm -rf /var/cache/apk/*

# GitHub CLI installation skipped for now - can be added later if needed

# ========================
#   Configuration Stage
# ========================
FROM dependencies AS config

# Create necessary directories with proper permissions
RUN mkdir -p /workspace /home/node/.claude /usr/local/share/npm-global /commandhistory \
    && chown -R node:node /workspace /home/node/.claude /usr/local/share /commandhistory

# Set up bash history persistence
RUN touch /commandhistory/.bash_history \
    && chown node:node /commandhistory/.bash_history

# ========================
#   Tools Installation Stage
# ========================
FROM config AS tools

# git-delta installation skipped for now - can be added later if needed

# Install ZSH with powerline10k theme
RUN sh -c "$(wget -O- https://github.com/deluan/zsh-in-docker/releases/download/v${ZSH_IN_DOCKER_VERSION}/zsh-in-docker.sh)" -- \
    -p git \
    -p fzf \
    -a "source /usr/share/doc/fzf/examples/key-bindings.zsh" \
    -a "source /usr/share/doc/fzf/examples/completion.zsh" \
    -a "export PROMPT_COMMAND='history -a' && export HISTFILE=/commandhistory/.bash_history" \
    -x

# ========================
#   Application Stage
# ========================
FROM tools AS application

# Copy scripts (copy at the end for better layer caching)
COPY --chown=node:node init-firewall.sh /usr/local/bin/
COPY --chown=node:node zai_install.sh /opt/src/scripts/

# Install Claude Code globally
RUN npm install -g @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}

# Set up sudoers for firewall script (as root)
USER root
RUN chmod +x /usr/local/bin/init-firewall.sh /opt/src/scripts/zai_install.sh && \
    echo "node ALL=(root) NOPASSWD: /usr/local/bin/init-firewall.sh" > /etc/sudoers.d/node-firewall && \
    chmod 0440 /etc/sudoers.d/node-firewall

# Run installation script once (as node user)
USER node
# Note: API key should be passed as build arg for security
ARG API_KEY=""
RUN if [ -n "$API_KEY" ]; then \
        /bin/bash -c "API_KEY=\"$API_KEY\" /opt/src/scripts/zai_install.sh"; \
    else \
        /bin/bash -c '/opt/src/scripts/zai_install.sh'; \
    fi

# ========================
#   Final Stage
# ========================
FROM application

# Set working directory
WORKDIR /workspace

# Switch to non-root user
USER node

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD claude --version || exit 1

# Default command
CMD ["/bin/zsh"]