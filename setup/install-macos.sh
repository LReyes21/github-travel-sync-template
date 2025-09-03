#!/bin/bash
# macOS Setup Script for GitHub Travel Sync Template

set -e

echo "🚀 GitHub Travel Sync Template - macOS Setup"
echo "==========================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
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

# Function to install via Homebrew
install_with_brew() {
    local package=$1
    local friendly_name=$2
    
    if command_exists brew; then
        print_working "Installing $friendly_name via Homebrew..."
        if brew install "$package"; then
            print_status "$friendly_name installed successfully"
            return 0
        else
            print_warning "Homebrew installation failed for $friendly_name"
            return 1
        fi
    else
        print_warning "Homebrew not available for $friendly_name installation"
        return 1
    fi
}

echo -e "${YELLOW}🔍 Checking system requirements...${NC}"

# Check macOS version
macos_version=$(sw_vers -productVersion)
print_status "macOS version: $macos_version"

# Check if Xcode Command Line Tools are installed
print_working "Checking Xcode Command Line Tools..."
if xcode-select -p >/dev/null 2>&1; then
    print_status "Xcode Command Line Tools installed"
else
    print_working "Installing Xcode Command Line Tools..."
    xcode-select --install
    print_info "Please complete the Xcode Command Line Tools installation and rerun this script"
    exit 1
fi

# Check and install Homebrew
print_working "Checking Homebrew installation..."
if ! command_exists brew; then
    print_working "Homebrew not found. Installing..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    
    # Add Homebrew to PATH for M1/M2 Macs
    if [[ $(uname -m) == "arm64" ]]; then
        echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
        eval "$(/opt/homebrew/bin/brew shellenv)"
    else
        echo 'eval "$(/usr/local/bin/brew shellenv)"' >> ~/.zprofile
        eval "$(/usr/local/bin/brew shellenv)"
    fi
    
    print_status "Homebrew installed successfully"
else
    brew_version=$(brew --version | head -n1)
    print_status "Homebrew found: $brew_version"
    
    # Update Homebrew
    print_working "Updating Homebrew..."
    brew update
fi

# Check and install Git
print_working "Checking Git installation..."
if ! command_exists git; then
    if ! install_with_brew "git" "Git"; then
        print_error "Failed to install Git"
        print_info "Please install Git manually from: https://git-scm.com/download/mac"
        exit 1
    fi
else
    git_version=$(git --version)
    print_status "Git found: $git_version"
fi

# Check and install GitHub CLI
print_working "Checking GitHub CLI installation..."
if ! command_exists gh; then
    if ! install_with_brew "gh" "GitHub CLI"; then
        print_error "Failed to install GitHub CLI"
        print_info "Please install GitHub CLI manually from: https://cli.github.com/"
        exit 1
    fi
else
    gh_version=$(gh --version | head -n1)
    print_status "GitHub CLI found: $gh_version"
fi

# Check SSH (should be built-in on macOS)
print_working "Checking SSH client..."
if command_exists ssh; then
    ssh_version=$(ssh -V 2>&1)
    print_status "SSH found: $ssh_version"
else
    print_error "SSH client not found (this is unusual for macOS)"
    print_info "SSH should be built-in on macOS. Please check your system."
fi

# Check for curl (should be built-in)
print_working "Checking curl..."
if command_exists curl; then
    curl_version=$(curl --version | head -n1)
    print_status "curl found: $curl_version"
else
    print_warning "curl not found. Installing via Homebrew..."
    install_with_brew "curl" "curl"
fi

# Create default directories
print_working "Creating default directories..."
for dir in "./config" "./scripts" "$HOME/.github-travel-sync"; do
    if [[ ! -d "$dir" ]]; then
        mkdir -p "$dir"
        print_status "Created directory: $dir"
    fi
done

# Set up shell configuration
print_working "Checking shell configuration..."
current_shell=$(echo $SHELL)
print_status "Current shell: $current_shell"

# Add useful aliases to shell configuration
shell_config=""
case "$current_shell" in
    */zsh)
        shell_config="$HOME/.zshrc"
        ;;
    */bash)
        shell_config="$HOME/.bash_profile"
        ;;
    */fish)
        shell_config="$HOME/.config/fish/config.fish"
        ;;
esac

if [[ -n "$shell_config" && -f "$shell_config" ]]; then
    if ! grep -q "github-travel-sync" "$shell_config"; then
        echo "" >> "$shell_config"
        echo "# GitHub Travel Sync aliases" >> "$shell_config"
        echo "alias gts-sync='./scripts/auto-sync-safe.sh --sync'" >> "$shell_config"
        echo "alias gts-status='./scripts/auto-sync-safe.sh --status'" >> "$shell_config"
        echo "alias gts-test='./scripts/auto-sync-safe.sh --test'" >> "$shell_config"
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
        print_info "  pbcopy < $ssh_key_path.pub"
        print_info "  Then paste at: https://github.com/settings/ssh/new"
        
        # Copy to clipboard if pbcopy is available
        if command_exists pbcopy; then
            pbcopy < "$ssh_key_path.pub"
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

# Install optional dependencies
print_working "Installing optional dependencies..."
optional_tools=("jq" "tree" "htop")

for tool in "${optional_tools[@]}"; do
    if ! command_exists "$tool"; then
        print_working "Installing $tool..."
        if brew install "$tool" >/dev/null 2>&1; then
            print_status "$tool installed"
        else
            print_warning "Failed to install $tool (optional)"
        fi
    else
        print_status "$tool already installed"
    fi
done

# Final verification
echo ""
echo -e "${MAGENTA}🎯 Setup Summary${NC}"
echo -e "${MAGENTA}===============${NC}"

tools=(
    "git:Git:true"
    "gh:GitHub CLI:true"
    "ssh:SSH Client:true"
    "curl:curl:true"
    "brew:Homebrew:true"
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
