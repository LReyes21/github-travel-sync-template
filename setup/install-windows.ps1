#!/usr/bin/env pwsh
# Windows Setup Script for GitHub Travel Sync Template
# Run as Administrator for full functionality

param(
    [switch]$Force,
    [switch]$SkipOptional
)

Write-Host "🚀 GitHub Travel Sync Template - Windows Setup" -ForegroundColor Magenta
Write-Host "=============================================" -ForegroundColor Magenta

# Check if running as Administrator
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Warning "⚠️ Not running as Administrator. Some features may require elevation."
    if (-not $Force) {
        $response = Read-Host "Continue anyway? (y/N)"
        if ($response -ne 'y' -and $response -ne 'Y') {
            Write-Host "❌ Setup cancelled. Run as Administrator for full functionality." -ForegroundColor Red
            exit 1
        }
    }
}

Write-Host "🔍 Checking system requirements..." -ForegroundColor Yellow

# Check PowerShell version
$psVersion = $PSVersionTable.PSVersion
Write-Host "   PowerShell version: $psVersion" -ForegroundColor Green

if ($psVersion.Major -lt 5) {
    Write-Host "❌ PowerShell 5.1+ required. Please update PowerShell." -ForegroundColor Red
    exit 1
}

# Check Windows version
$osVersion = [System.Environment]::OSVersion.Version
Write-Host "   Windows version: $osVersion" -ForegroundColor Green

# Function to test if a command exists
function Test-Command {
    param($Command)
    try {
        Get-Command $Command -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

# Function to install via winget if available
function Install-WithWinget {
    param($PackageId, $FriendlyName)
    
    if (Test-Command "winget") {
        Write-Host "📦 Installing $FriendlyName via winget..." -ForegroundColor Yellow
        try {
            winget install $PackageId --accept-package-agreements --accept-source-agreements
            Write-Host "✅ $FriendlyName installed successfully" -ForegroundColor Green
            return $true
        } catch {
            Write-Host "⚠️ Winget installation failed for $FriendlyName" -ForegroundColor Yellow
            return $false
        }
    }
    return $false
}

# Check and install Git
Write-Host "🔧 Checking Git installation..." -ForegroundColor Yellow
if (-not (Test-Command "git")) {
    Write-Host "📦 Git not found. Installing..." -ForegroundColor Yellow
    
    if (-not (Install-WithWinget "Git.Git" "Git for Windows")) {
        Write-Host "💡 Please install Git manually from: https://git-scm.com/download/win" -ForegroundColor Cyan
        Write-Host "   Or run: winget install Git.Git" -ForegroundColor Cyan
        
        if (-not $SkipOptional) {
            Read-Host "Press Enter after installing Git to continue..."
        }
    }
} else {
    $gitVersion = git --version
    Write-Host "✅ Git found: $gitVersion" -ForegroundColor Green
}

# Check and install GitHub CLI
Write-Host "🔧 Checking GitHub CLI installation..." -ForegroundColor Yellow
if (-not (Test-Command "gh")) {
    Write-Host "📦 GitHub CLI not found. Installing..." -ForegroundColor Yellow
    
    if (-not (Install-WithWinget "GitHub.cli" "GitHub CLI")) {
        Write-Host "💡 Please install GitHub CLI manually from: https://cli.github.com/" -ForegroundColor Cyan
        Write-Host "   Or run: winget install GitHub.cli" -ForegroundColor Cyan
        
        if (-not $SkipOptional) {
            Read-Host "Press Enter after installing GitHub CLI to continue..."
        }
    }
} else {
    $ghVersion = gh --version | Select-Object -First 1
    Write-Host "✅ GitHub CLI found: $ghVersion" -ForegroundColor Green
}

# Check OpenSSH
Write-Host "🔧 Checking OpenSSH client..." -ForegroundColor Yellow
if (-not (Test-Command "ssh")) {
    Write-Host "📦 OpenSSH client not found. Installing..." -ForegroundColor Yellow
    
    if ($isAdmin) {
        try {
            # Install OpenSSH Client via Windows Feature
            Add-WindowsCapability -Online -Name OpenSSH.Client
            Write-Host "✅ OpenSSH Client installed" -ForegroundColor Green
        } catch {
            Write-Host "⚠️ Failed to install OpenSSH Client automatically" -ForegroundColor Yellow
            Write-Host "💡 Please install OpenSSH manually via Windows Settings > Apps > Optional Features" -ForegroundColor Cyan
        }
    } else {
        Write-Host "⚠️ Administrator privileges required to install OpenSSH Client" -ForegroundColor Yellow
        Write-Host "💡 Please install via Windows Settings > Apps > Optional Features" -ForegroundColor Cyan
    }
} else {
    $sshVersion = ssh -V 2>&1
    Write-Host "✅ OpenSSH found: $sshVersion" -ForegroundColor Green
}

# Create default directories
Write-Host "📁 Creating default directories..." -ForegroundColor Yellow
$configDir = ".\config"
$scriptsDir = ".\scripts"
$logsDir = "$env:TEMP\github-travel-sync"

@($configDir, $scriptsDir, $logsDir) | ForEach-Object {
    if (-not (Test-Path $_)) {
        New-Item -ItemType Directory -Path $_ -Force | Out-Null
        Write-Host "✅ Created directory: $_" -ForegroundColor Green
    }
}

# Setup PowerShell execution policy
Write-Host "🔧 Checking PowerShell execution policy..." -ForegroundColor Yellow
$executionPolicy = Get-ExecutionPolicy -Scope CurrentUser

if ($executionPolicy -eq "Restricted" -or $executionPolicy -eq "Undefined") {
    Write-Host "📦 Setting PowerShell execution policy..." -ForegroundColor Yellow
    try {
        Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
        Write-Host "✅ PowerShell execution policy set to RemoteSigned" -ForegroundColor Green
    } catch {
        Write-Host "⚠️ Failed to set execution policy. You may need to run:" -ForegroundColor Yellow
        Write-Host "   Set-ExecutionPolicy RemoteSigned -Scope CurrentUser" -ForegroundColor Cyan
    }
} else {
    Write-Host "✅ PowerShell execution policy: $executionPolicy" -ForegroundColor Green
}

# Check GitHub authentication
Write-Host "🔧 Checking GitHub authentication..." -ForegroundColor Yellow
if (Test-Command "gh") {
    try {
        $ghUser = gh auth status 2>&1
        if ($ghUser -match "Logged in to github.com as") {
            Write-Host "✅ GitHub CLI authenticated" -ForegroundColor Green
        } else {
            Write-Host "⚠️ GitHub CLI not authenticated" -ForegroundColor Yellow
            Write-Host "💡 Run: gh auth login" -ForegroundColor Cyan
        }
    } catch {
        Write-Host "⚠️ GitHub CLI authentication check failed" -ForegroundColor Yellow
        Write-Host "💡 Run: gh auth login" -ForegroundColor Cyan
    }
}

# Generate SSH key if needed
Write-Host "🔧 Checking SSH configuration..." -ForegroundColor Yellow
$sshDir = "$env:USERPROFILE\.ssh"
$sshKeyPath = "$sshDir\id_ed25519"

if (-not (Test-Path $sshKeyPath)) {
    Write-Host "🔑 SSH key not found. Generating..." -ForegroundColor Yellow
    
    if (-not (Test-Path $sshDir)) {
        New-Item -ItemType Directory -Path $sshDir -Force | Out-Null
    }
    
    $email = Read-Host "Enter your email for SSH key generation"
    if ($email) {
        ssh-keygen -t ed25519 -C "$email" -f "$sshKeyPath" -N '""'
        Write-Host "✅ SSH key generated at $sshKeyPath" -ForegroundColor Green
        Write-Host "💡 Add the public key to GitHub:" -ForegroundColor Cyan
        Write-Host "   cat $sshKeyPath.pub | clip" -ForegroundColor Cyan
        Write-Host "   Then paste at: https://github.com/settings/ssh/new" -ForegroundColor Cyan
    }
} else {
    Write-Host "✅ SSH key found at $sshKeyPath" -ForegroundColor Green
}

# Final verification
Write-Host "`n🎯 Setup Summary" -ForegroundColor Magenta
Write-Host "===============" -ForegroundColor Magenta

$tools = @(
    @{ Name = "PowerShell"; Command = "pwsh"; Required = $true },
    @{ Name = "Git"; Command = "git"; Required = $true },
    @{ Name = "GitHub CLI"; Command = "gh"; Required = $true },
    @{ Name = "SSH"; Command = "ssh"; Required = $true }
)

$allGood = $true
foreach ($tool in $tools) {
    if (Test-Command $tool.Command) {
        Write-Host "✅ $($tool.Name)" -ForegroundColor Green
    } else {
        Write-Host "❌ $($tool.Name)" -ForegroundColor Red
        if ($tool.Required) {
            $allGood = $false
        }
    }
}

if ($allGood) {
    Write-Host "`n🎉 Setup completed successfully!" -ForegroundColor Green
    Write-Host "Next steps:" -ForegroundColor Yellow
    Write-Host "1. Configure your repositories in config/laptop-config.ps1" -ForegroundColor Cyan
    Write-Host "2. Set up SSH keys for GitHub (if not done already)" -ForegroundColor Cyan
    Write-Host "3. Run: .\scripts\auto-sync-safe.ps1 -Test" -ForegroundColor Cyan
} else {
    Write-Host "`n⚠️ Setup incomplete. Please install missing tools." -ForegroundColor Yellow
}

Write-Host "`n📖 For detailed setup instructions, see: docs/SETUP-GUIDE.md" -ForegroundColor Cyan
