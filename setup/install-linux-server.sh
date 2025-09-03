#!/bin/bash
# Linux Server Setup Script for GitHub Travel Sync Template

set -e

echo "🚀 GitHub Travel Sync Template - Linux Server Setup"
echo "==============================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️ $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_info() {
    echo -e "${CYAN}💡 $1${NC}"
}

print_working() {
    echo -e "${YELLOW}🔧 $1${NC}"
}

# Function to check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Function to detect Linux distribution
detect_distro() {
    if [[ -f /etc/os-release ]]; then
        . /etc/os-release
        echo "$ID"
    elif [[ -f /etc/redhat-release ]]; then
        echo "rhel"
    elif [[ -f /etc/debian_version ]]; then
        echo "debian"
    else
        echo "unknown"
    fi
}

# Function to install packages based on distribution
install_package() {
    local package=$1
    local distro
    distro=$(detect_distro)
    
    case "$distro" in
        ubuntu|debian)
            print_working "Installing $package via apt..."
            sudo apt update && sudo apt install -y "$package"
            ;;
        fedora)
            print_working "Installing $package via dnf..."
            sudo dnf install -y "$package"
            ;;
        centos|rhel)
            print_working "Installing $package via yum..."
            sudo yum install -y "$package"
            ;;
        arch|manjaro)
            print_working "Installing $package via pacman..."
            sudo pacman -S --noconfirm "$package"
            ;;
        opensuse*)
            print_working "Installing $package via zypper..."
            sudo zypper install -y "$package"
            ;;
        *)
            print_error "Unsupported distribution: $distro"
            return 1
            ;;
    esac
}

echo -e "${YELLOW}🔍 Checking system requirements...${NC}"

# Detect distribution
distro=$(detect_distro)
print_status "Detected distribution: $distro"

# Check for sudo access
print_working "Checking sudo access..."
if sudo -n true 2>/dev/null; then
    print_status "Sudo access confirmed"
else
    print_info "This script requires sudo access for package installation and systemd setup"
    sudo true  # Prompt for password
fi

# Check if systemd is available
print_working "Checking systemd availability..."
if command_exists systemctl; then
    print_status "systemd detected"
else
    print_warning "systemd not detected. Automated scheduling may not work."
fi

# Update package manager
print_working "Updating package manager..."
case "$distro" in
    ubuntu|debian)
        sudo apt update
        ;;
    fedora)
        sudo dnf update -y --refresh
        ;;
    centos|rhel)
        sudo yum update -y
        ;;
    arch|manjaro)
        sudo pacman -Sy
        ;;
    opensuse*)
        sudo zypper refresh
        ;;
esac

# Check and install Git
print_working "Checking Git installation..."
if ! command_exists git; then
    print_working "Git not found. Installing..."
    install_package "git"
else
    git_version=$(git --version)
    print_status "Git found: $git_version"
fi

# Check and install curl/wget
print_working "Checking curl and wget..."
for tool in curl wget; do
    if ! command_exists "$tool"; then
        print_working "$tool not found. Installing..."
        install_package "$tool"
    else
        print_status "$tool found"
    fi
done

# Install GitHub CLI
print_working "Checking GitHub CLI installation..."
if ! command_exists gh; then
    print_working "GitHub CLI not found. Installing..."
    
    case "$distro" in
        ubuntu|debian)
            # Install GitHub CLI official repository
            curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
            sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg
            echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
            sudo apt update
            sudo apt install -y gh
            ;;
        fedora)
            sudo dnf install -y 'dnf-command(config-manager)'
            sudo dnf config-manager --add-repo https://cli.github.com/packages/rpm/gh-cli.repo
            sudo dnf install -y gh
            ;;
        centos|rhel)
            sudo yum install -y yum-utils
            sudo yum-config-manager --add-repo https://cli.github.com/packages/rpm/gh-cli.repo
            sudo yum install -y gh
            ;;
        arch|manjaro)
            install_package "github-cli"
            ;;
        opensuse*)
            sudo zypper addrepo https://cli.github.com/packages/rpm/gh-cli.repo
            sudo zypper refresh
            sudo zypper install -y gh
            ;;
        *)
            print_warning "Unable to install GitHub CLI automatically for $distro"
            print_info "Please install manually from: https://cli.github.com/"
            ;;
    esac
else
    gh_version=$(gh --version | head -n1)
    print_status "GitHub CLI found: $gh_version"
fi

# Check SSH server and client
print_working "Checking SSH installation..."
ssh_packages=()

if ! command_exists ssh; then
    case "$distro" in
        ubuntu|debian)
            ssh_packages+=("openssh-client")
            ;;
        *)
            ssh_packages+=("openssh-clients")
            ;;
    esac
fi

if ! command_exists sshd; then
    case "$distro" in
        ubuntu|debian)
            ssh_packages+=("openssh-server")
            ;;
        *)
            ssh_packages+=("openssh-server")
            ;;
    esac
fi

if [[ ${#ssh_packages[@]} -gt 0 ]]; then
    print_working "Installing SSH packages: ${ssh_packages[*]}"
    for package in "${ssh_packages[@]}"; do
        install_package "$package"
    done
fi

if command_exists ssh; then
    ssh_version=$(ssh -V 2>&1)
    print_status "SSH client found: $ssh_version"
fi

if command_exists sshd; then
    print_status "SSH server found"
    
    # Enable and start SSH service
    if command_exists systemctl; then
        print_working "Enabling SSH service..."
        sudo systemctl enable ssh 2>/dev/null || sudo systemctl enable sshd 2>/dev/null || true
        sudo systemctl start ssh 2>/dev/null || sudo systemctl start sshd 2>/dev/null || true
        print_status "SSH service enabled and started"
    fi
fi

# Install server utilities
print_working "Installing server utilities..."
server_tools=("htop" "tree" "nano" "cron")

for tool in "${server_tools[@]}"; do
    if ! command_exists "$tool"; then
        print_working "Installing $tool..."
        if install_package "$tool" 2>/dev/null; then
            print_status "$tool installed"
        else
            print_warning "Failed to install $tool (optional)"
        fi
    else
        print_status "$tool already installed"
    fi
done

# Create service user (optional)
service_user="github-sync"
print_working "Setting up service user..."

if ! id "$service_user" &>/dev/null; then
    echo -n "Create dedicated service user '$service_user'? (y/N): "
    read -r create_user
    
    if [[ "$create_user" =~ ^[Yy]$ ]]; then
        sudo useradd -r -s /bin/bash -d "/home/$service_user" -m "$service_user"
        print_status "Service user '$service_user' created"
        
        # Add to necessary groups
        sudo usermod -a -G users "$service_user"
        
        print_info "You may want to configure SSH access for the service user"
    fi
else
    print_status "Service user '$service_user' already exists"
fi

# Create default directories
print_working "Creating default directories..."
current_user=$(whoami)
for dir in "./config" "./scripts" "/home/$current_user/.github-travel-sync" "/var/log/github-travel-sync"; do
    if [[ ! -d "$dir" ]]; then
        if [[ "$dir" == "/var/log/github-travel-sync" ]]; then
            sudo mkdir -p "$dir"
            sudo chown "$current_user:$current_user" "$dir"
        else
            mkdir -p "$dir"
        fi
        print_status "Created directory: $dir"
    fi
done

# Set up systemd service template
if command_exists systemctl; then
    print_working "Creating systemd service template..."
    
    cat > "./systemd/github-travel-sync.service" << 'EOF'
[Unit]
Description=GitHub Travel Sync Service
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
User=%i
WorkingDirectory=/home/%i/github-travel-sync
ExecStart=/home/%i/github-travel-sync/scripts/server-sync-safe.sh
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

    cat > "./systemd/github-travel-sync.timer" << 'EOF'
[Unit]
Description=Run GitHub Travel Sync every 2 hours
Requires=github-travel-sync@%i.service

[Timer]
OnBootSec=10min
OnUnitActiveSec=2h
Persistent=true

[Install]
WantedBy=timers.target
EOF

    print_status "Systemd service templates created"
    print_info "To install: sudo cp systemd/* /etc/systemd/system/"
    print_info "To enable: sudo systemctl enable --now github-travel-sync@\$USER.timer"
fi

# Set up log rotation
print_working "Setting up log rotation..."
if command_exists logrotate; then
    sudo tee "/etc/logrotate.d/github-travel-sync" > /dev/null << 'EOF'
/var/log/github-travel-sync/*.log {
    daily
    missingok
    rotate 30
    compress
    delaycompress
    notifempty
    create 644 $USER $USER
}
EOF
    print_status "Log rotation configured"
fi

# Check GitHub authentication
print_working "Checking GitHub authentication..."
if command_exists gh; then
    if gh auth status >/dev/null 2>&1; then
        print_status "GitHub CLI authenticated"
    else
        print_warning "GitHub CLI not authenticated"
        print_info "Run: gh auth login"
    fi
fi

# Generate SSH key if needed
print_working "Checking SSH configuration..."
ssh_dir="$HOME/.ssh"
ssh_key_path="$ssh_dir/id_ed25519"

if [[ ! -f "$ssh_key_path" ]]; then
    print_working "SSH key not found. Generating..."
    
    mkdir -p "$ssh_dir"
    chmod 700 "$ssh_dir"
    
    echo -n "Enter your email for SSH key generation: "
    read -r email
    
    if [[ -n "$email" ]]; then
        ssh-keygen -t ed25519 -C "$email" -f "$ssh_key_path" -N ""
        chmod 600 "$ssh_key_path"
        chmod 644 "$ssh_key_path.pub"
        
        print_status "SSH key generated at $ssh_key_path"
        print_info "Add the public key to GitHub:"
        print_info "  cat $ssh_key_path.pub"
        print_info "  Then paste at: https://github.com/settings/ssh/new"
    fi
else
    print_status "SSH key found at $ssh_key_path"
fi

# Final verification
echo ""
echo -e "${MAGENTA}🎯 Server Setup Summary${NC}"
echo -e "${MAGENTA}=====================${NC}"

tools=(
    "git:Git:true"
    "gh:GitHub CLI:true"
    "ssh:SSH Client:true"
    "sshd:SSH Server:false"
    "systemctl:systemd:false"
)

all_good=true
for tool_info in "${tools[@]}"; do
    IFS=':' read -r command friendly_name required <<< "$tool_info"
    
    if command_exists "$command"; then
        print_status "$friendly_name"
    else
        if [[ "$required" == "true" ]]; then
            print_error "$friendly_name"
            all_good=false
        else
            print_warning "$friendly_name (optional)"
        fi
    fi
done

echo ""
if [[ "$all_good" == "true" ]]; then
    echo -e "${GREEN}🎉 Server setup completed successfully!${NC}"
    echo -e "${YELLOW}Next steps:${NC}"
    echo -e "${CYAN}1. Configure repositories in config/server-config.sh${NC}"
    echo -e "${CYAN}2. Set up SSH keys for GitHub access${NC}"
    echo -e "${CYAN}3. Install systemd services if desired${NC}"
    echo -e "${CYAN}4. Configure firewall for SSH access if needed${NC}"
else
    echo -e "${YELLOW}⚠️ Setup incomplete. Please install missing required tools.${NC}"
fi

echo ""
echo -e "${CYAN}📖 For detailed setup instructions, see: docs/SETUP-GUIDE.md${NC}"
