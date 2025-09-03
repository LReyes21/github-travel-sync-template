#!/bin/bash
# Linux Desktop Setup Script for GitHub Travel Sync Template

set -e

echo "🚀 GitHub Travel Sync Template - Linux Desktop Setup"
echo "================================================="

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
    local distro=$(detect_distro)
    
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
    print_info "This script requires sudo access for package installation"
    sudo true  # Prompt for password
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

# Check SSH client
print_working "Checking SSH client..."
if ! command_exists ssh; then
    print_working "SSH client not found. Installing..."
    case "$distro" in
        ubuntu|debian)
            install_package "openssh-client"
            ;;
        *)
            install_package "openssh-clients"
            ;;
    esac
else
    ssh_version=$(ssh -V 2>&1)
    print_status "SSH found: $ssh_version"
fi

# Install useful development tools
print_working "Installing useful development tools..."
dev_tools=("jq" "tree" "htop" "nano" "vim")

for tool in "${dev_tools[@]}"; do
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

# Create default directories
print_working "Creating default directories..."
for dir in "./config" "./scripts" "$HOME/.github-travel-sync"; do
    if [[ ! -d "$dir" ]]; then
        mkdir -p "$dir"
        print_status "Created directory: $dir"
    fi
done

# Set up shell configuration
print_working "Setting up shell configuration..."
current_shell=$(basename "$SHELL")
print_status "Current shell: $current_shell"

# Add useful aliases to shell configuration
shell_config=""
case "$current_shell" in
    bash)
        shell_config="$HOME/.bashrc"
        ;;
    zsh)
        shell_config="$HOME/.zshrc"
        ;;
    fish)
        shell_config="$HOME/.config/fish/config.fish"
        mkdir -p "$(dirname "$shell_config")"
        ;;
esac

if [[ -n "$shell_config" ]]; then
    if [[ ! -f "$shell_config" ]] || ! grep -q "github-travel-sync" "$shell_config"; then
        {
            echo ""
            echo "# GitHub Travel Sync aliases"
            echo "alias gts-sync='./scripts/auto-sync-safe.sh --sync'"
            echo "alias gts-status='./scripts/auto-sync-safe.sh --status'"
            echo "alias gts-test='./scripts/auto-sync-safe.sh --test'"
        } >> "$shell_config"
        print_status "Added GitHub Travel Sync aliases to $shell_config"
    fi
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
        
        # Copy to clipboard if xclip is available
        if command_exists xclip; then
            xclip -selection clipboard < "$ssh_key_path.pub"
            print_status "Public key copied to clipboard!"
        elif command_exists xsel; then
            xsel --clipboard --input < "$ssh_key_path.pub"
            print_status "Public key copied to clipboard!"
        fi
    fi
else
    print_status "SSH key found at $ssh_key_path"
fi

# Set up SSH config for GitHub
ssh_config="$ssh_dir/config"
if [[ ! -f "$ssh_config" ]] || ! grep -q "github.com" "$ssh_config"; then
    print_working "Setting up SSH config for GitHub..."
    
    cat >> "$ssh_config" << EOF

# GitHub configuration
Host github.com
    HostName github.com
    User git
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
EOF
    
    chmod 600 "$ssh_config"
    print_status "SSH config updated for GitHub"
fi

# Final verification
echo ""
echo -e "${MAGENTA}🎯 Setup Summary${NC}"
echo -e "${MAGENTA}===============${NC}"

tools=(
    "git:Git:true"
    "gh:GitHub CLI:true"
    "ssh:SSH Client:true"
    "curl:curl:true"
)

all_good=true
for tool_info in "${tools[@]}"; do
    IFS=':' read -r command friendly_name required <<< "$tool_info"
    
    if command_exists "$command"; then
        print_status "$friendly_name"
    else
        print_error "$friendly_name"
        if [[ "$required" == "true" ]]; then
            all_good=false
        fi
    fi
done

echo ""
if [[ "$all_good" == "true" ]]; then
    echo -e "${GREEN}🎉 Setup completed successfully!${NC}"
    echo -e "${YELLOW}Next steps:${NC}"
    echo -e "${CYAN}1. Configure your repositories in config/laptop-config.ps1${NC}"
    echo -e "${CYAN}2. Set up SSH keys for GitHub (if not done already)${NC}"
    echo -e "${CYAN}3. Run: ./scripts/auto-sync-safe.sh --test${NC}"
    echo -e "${CYAN}4. Reload your shell: source $shell_config${NC}"
else
    echo -e "${YELLOW}⚠️ Setup incomplete. Please install missing tools.${NC}"
fi

echo ""
echo -e "${CYAN}📖 For detailed setup instructions, see: docs/SETUP-GUIDE.md${NC}"
