# Claude Code Development Environment

A Dockerized development environment for [Claude Code](https://claude.com/claude-code) with a complete development toolchain pre-configured.

## 🚀 Features

- **Pre-configured Claude Code**: Ready-to-use with Z.AI API integration
- **Complete Development Stack**: Node.js, npm, Python, C/C++ build tools
- **Modern Shell**: Zsh with Oh My Zsh and Powerlevel10k theme
- **Productivity Tools**: Git, fzf fuzzy finder, jq, curl, wget, vim, nano
- **Security-Focused**: Hardened permissions, secure installation practices
- **Persistent History**: Command history preserved across container restarts

## 📋 Prerequisites

- [Docker](https://www.docker.com/get-started/) installed and running
- [Docker Compose](https://docs.docker.com/compose/install/) (if using Docker Compose method)
- Z.AI API key (get yours from [z.ai/manage-apikey/apikey-list](https://z.ai/manage-apikey/apikey-list))

## 🔑 Setup

### 1. Get Your API Key

1. Visit [z.ai/manage-apikey/apikey-list](https://z.ai/manage-apikey/apikey-list)
2. Copy your API key

### 2. Configure Environment

Create a `.env` file in the project root:

```bash
API_KEY="your-api-key-here"
```

**Important**: Never commit the `.env` file to version control! Add it to your `.gitignore`.

### 3. Build and Run

#### Option A: Docker Compose (Recommended)

```bash
# Build the image
docker-compose build

# Run interactively
docker-compose run --rm claude-dev

# Or run in the background and attach
docker-compose up -d
docker-compose exec claude-dev zsh
```

#### Option B: Docker CLI

```bash
# Build with API key
docker build --build-arg API_KEY="your-api-key-here" -t claude-dev .

# Run interactively
docker run -it claude-dev

# Or mount your workspace
docker run -it -v $(pwd):/workspace claude-dev
```

## 🛠️ What's Included

### Development Tools
- **Node.js** v22 with npm
- **Python** 3
- **Build Tools**: CMake, Make, GCC/G++
- **Version Control**: Git with enhanced features
- **Editors**: Vim, Nano
- **Shell**: Zsh with Oh My Zsh + Powerlevel10k

### Productivity Tools
- **fzf**: Command-line fuzzy finder
- **jq**: JSON processor
- **curl/wget**: Web tools
- **less**: File pager
- **tree**: Directory listing (if available)

### Security Features
- Non-root user execution
- Secure file permissions
- Validated package installations
- Input validation for API keys

## 📁 Project Structure

```
claude_development/
├── Dockerfile              # Multi-stage Docker build
├── docker-compose.yml      # Docker Compose configuration
├── zai_install.sh         # Claude Code installation script
├── init-firewall.sh       # Firewall initialization
├── .env                   # Environment variables (DO NOT COMMIT)
├── .gitignore            # Git ignore rules
└── README.md             # This file
```

## 🚦 Usage

Once inside the container:

```bash
# Start Claude Code
claude

# Check your Claude Code version
claude --version

# Use Claude Code for development
claude "Create a React component for user authentication"

# Exit the container
exit
```

## ⚙️ Configuration

### Claude Code Configuration
The installation script automatically configures Claude Code with:
- Z.AI API endpoint
- Secure API key handling
- Optimized model settings
- Disabled non-essential telemetry

### Environment Variables
- `API_KEY`: Your Z.AI API key (required)
- `NODE_OPTIONS`: Node.js runtime options (configured for development)
- `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`: Reduces telemetry

## 🔧 Customization

### Adding New Tools
To add additional development tools, modify the `Dockerfile` in the `dependencies` stage:

```dockerfile
RUN apk add --no-cache \
    # existing tools...
    your-new-tool \
    another-tool
```

### Custom Shell Configuration
Your custom Zsh configuration can be added to the ZSH installation step in the Dockerfile.

### Volume Mounting
Mount your development workspace:

```bash
# Using Docker Compose
docker-compose run --rm -v /path/to/your/project:/workspace claude-dev

# Using Docker CLI
docker run -it -v /path/to/your/project:/workspace claude-dev
```

## 🔒 Security Considerations

- The container runs as a non-root user (`node`)
- Sensitive files have restricted permissions (600/700)
- API keys are passed securely via build arguments
- All installations are validated before execution

## 🐛 Troubleshooting

### Build Issues
```bash
# Clean build cache
docker builder prune -f

# Rebuild from scratch
docker-compose build --no-cache
```

### API Key Issues
1. Ensure your API key is correctly formatted
2. Check that the `.env` file is in the project root
3. Verify your API key is active at [z.ai](https://z.ai)

### Permission Issues
```bash
# Fix file permissions on host
sudo chown -R $USER:$USER .
```

## 📝 Development

### Local Development
To test changes locally:

```bash
# Build with current directory context
docker-compose build

# Run with interactive shell
docker-compose run --rm claude-dev zsh
```

### Testing Installation Script
Test the installation script without Docker:

```bash
# Set API key
export API_KEY="your-api-key"

# Run script
./zai_install.sh
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test thoroughly
5. Submit a pull request

## 📄 License

This project is provided as-is for development purposes. Please refer to the licenses of the included tools and Claude Code for specific terms.

## 🆘 Support

For issues related to:
- **Claude Code**: Visit [Claude Code documentation](https://docs.claude.com/claude-code)
- **Z.AI API**: Visit [z.ai](https://z.ai)
- **Docker**: Refer to [Docker documentation](https://docs.docker.com/)

---

**⚠️ Important**: Never commit API keys or sensitive information to version control. Always use environment variables or secure secret management.