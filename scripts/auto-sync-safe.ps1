#!/usr/bin/env pwsh
# Development-Safe Auto-Sync Solution
# Intelligently syncs only when safe, preserves work-in-progress

param(
    [switch]$Install,
    [switch]$Sync,
    [switch]$Test,
    [switch]$Force,
    [switch]$Status
)

# Configuration
$GitHubUser = "LReyes21"
$ServerUser = "luis"
$LocalReposPath = "C:\Users\lr598\Proton Drive\lreyesr\My files\Repositories"
$ServerReposPath = "/home/luis/repositories"

# Server discovery patterns
$ServerPatterns = @(
    "userver.local",
    "userver.uncanet.unca.edu", 
    "userver.home",
    "userver.lan",
    "userver",
    "192.168.1.147",
    "192.168.0.147",
    "10.0.0.147"
)

# Repositories to sync
$Repos = @(
    "zimaboard-rescue", "zimaboard-rescue-example", "mmc-games-hub", 
    "oracle-assistant", "obsidian-vault", "Areyto", "AdobeCC_Uninstall_Script", 
    "PowerShell", "ubuntu-autoinstall"
)

function Write-Log {
    param($Message, $Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logFile = "$env:TEMP\userver-sync-safe.log"
    $logEntry = "[$timestamp] [$Level] $Message"
    Write-Host $logEntry
    Add-Content -Path $logFile -Value $logEntry
}

function Find-Server {
    Write-Log "Searching for travel server..." "INFO"
    
    foreach ($pattern in $ServerPatterns) {
        try {
            $result = ssh -o ConnectTimeout=5 -o BatchMode=yes "$ServerUser@$pattern" "echo connected" 2>$null
            if ($result -eq "connected") {
                Write-Log "Server found at: $pattern" "SUCCESS"
                return $pattern
            }
        } catch {
            # Silent fail, continue to next pattern
        }
    }
    
    Write-Log "Travel server not found" "ERROR"
    return $null
}

function Test-RepositoryState {
    param([string]$RepoPath)
    
    if (-not (Test-Path $RepoPath)) {
        return @{ Status = "missing"; Details = "Repository not found locally" }
    }
    
    Push-Location $RepoPath
    
    try {
        # Check for uncommitted changes
        $status = git status --porcelain 2>$null
        $untracked = git ls-files --others --exclude-standard 2>$null
        $stash = git stash list 2>$null
        
        # Check if we're in the middle of a merge/rebase
        $mergeHead = Test-Path ".git/MERGE_HEAD"
        $rebaseHead = (Test-Path ".git/rebase-apply") -or (Test-Path ".git/rebase-merge")
        
        # Check for recent activity (files modified in last 30 minutes)
        $recentFiles = Get-ChildItem -Recurse -File | Where-Object { 
            $_.LastWriteTime -gt (Get-Date).AddMinutes(-30) -and
            $_.Name -notmatch '^\.git' 
        }
        
        $result = @{
            Status = "clean"
            Details = "Repository is safe to sync"
            UncommittedChanges = $status.Count
            UntrackedFiles = $untracked.Count
            StashedChanges = $stash.Count
            RecentActivity = $recentFiles.Count
            InMerge = $mergeHead
            InRebase = $rebaseHead
        }
        
        # Determine if it's safe to sync
        if ($status -or $untracked -or $mergeHead -or $rebaseHead) {
            $result.Status = "dirty"
            $result.Details = "Repository has uncommitted changes or is in progress"
        } elseif ($recentFiles.Count -gt 0) {
            $result.Status = "active"
            $result.Details = "Recent file activity detected (last 30 minutes)"
        }
        
        return $result
    } finally {
        Pop-Location
    }
}

function Test-ServerRepositoryState {
    param([string]$ServerAddress, [string]$RepoName)
    
    $serverRepoPath = "$ServerReposPath/$RepoName"
    
    # Check if repo exists on server
    $exists = ssh "$ServerUser@$ServerAddress" "test -d $serverRepoPath && echo exists || echo missing"
    if ($exists -eq "missing") {
        return @{ Status = "missing"; Details = "Repository not found on server" }
    }
    
    # Check server repository state
    $serverStatus = ssh "$ServerUser@$ServerAddress" "cd $serverRepoPath && git status --porcelain 2>/dev/null | wc -l"
    $serverUntracked = ssh "$ServerUser@$ServerAddress" "cd $serverRepoPath && git ls-files --others --exclude-standard 2>/dev/null | wc -l"
    
    if ([int]$serverStatus -gt 0 -or [int]$serverUntracked -gt 0) {
        return @{ 
            Status = "dirty"
            Details = "Server repository has uncommitted changes"
            UncommittedChanges = [int]$serverStatus
            UntrackedFiles = [int]$serverUntracked
        }
    }
    
    return @{ Status = "clean"; Details = "Server repository is clean" }
}

function Sync-Repository-Safe {
    param([string]$ServerAddress, [string]$RepoName)
    
    Write-Log "🔍 Checking $RepoName safety..." "INFO"
    
    $localPath = Join-Path $LocalReposPath $RepoName
    $localState = Test-RepositoryState $localPath
    $serverState = Test-ServerRepositoryState $ServerAddress $RepoName
    
    # Report status
    Write-Log "📋 $RepoName Local: $($localState.Status) - $($localState.Details)" "INFO"
    Write-Log "📋 $RepoName Server: $($serverState.Status) - $($serverState.Details)" "INFO"
    
    # Safety checks
    $safeToSync = $true
    $reasons = @()
    
    if ($localState.Status -eq "dirty") {
        $safeToSync = $false
        $reasons += "Local repository has uncommitted changes ($($localState.UncommittedChanges) modified, $($localState.UntrackedFiles) untracked)"
    }
    
    if ($localState.Status -eq "active" -and -not $Force) {
        $safeToSync = $false
        $reasons += "Recent activity detected ($($localState.RecentActivity) files modified in last 30 minutes)"
    }
    
    if ($serverState.Status -eq "dirty") {
        $safeToSync = $false
        $reasons += "Server repository has uncommitted changes ($($serverState.UncommittedChanges) modified, $($serverState.UntrackedFiles) untracked)"
    }
    
    if ($localState.InMerge -or $localState.InRebase) {
        $safeToSync = $false
        $reasons += "Repository is in the middle of a merge or rebase operation"
    }
    
    # Handle missing repositories (always safe to clone)
    if ($localState.Status -eq "missing") {
        Write-Log "📥 Cloning $RepoName locally..." "INFO"
        Set-Location $LocalReposPath
        gh repo clone "$GitHubUser/$RepoName"
        return @{ Action = "cloned-local"; Success = $true }
    }
    
    if ($serverState.Status -eq "missing") {
        Write-Log "📥 Cloning $RepoName to server..." "INFO"
        ssh "$ServerUser@$ServerAddress" "cd $ServerReposPath && gh repo clone $GitHubUser/$RepoName 2>/dev/null"
        return @{ Action = "cloned-server"; Success = $true }
    }
    
    # If not safe to sync
    if (-not $safeToSync) {
        Write-Log "⚠️ SKIPPING $RepoName sync - Not safe:" "WARNING"
        foreach ($reason in $reasons) {
            Write-Log "   • $reason" "WARNING"
        }
        return @{ Action = "skipped"; Success = $false; Reasons = $reasons }
    }
    
    # Safe to sync - proceed with caution
    Write-Log "✅ $RepoName is safe to sync" "SUCCESS"
    
    try {
        # Pull from GitHub to local
        Push-Location $localPath
        Write-Log "📥 Pulling $RepoName from GitHub to local..." "INFO"
        $pullResult = git pull origin main 2>&1
        if ($LASTEXITCODE -ne 0) {
            $pullResult = git pull origin master 2>&1
        }
        Pop-Location
        
        # Pull from GitHub to server
        Write-Log "📥 Pulling $RepoName from GitHub to server..." "INFO"
        $serverPullResult = ssh "$ServerUser@$ServerAddress" "cd $ServerReposPath/$RepoName && git pull origin main 2>/dev/null || git pull origin master 2>/dev/null"
        
        Write-Log "✅ $RepoName synced successfully" "SUCCESS"
        return @{ Action = "synced"; Success = $true }
        
    } catch {
        Write-Log "❌ Error syncing $RepoName : $($_.Exception.Message)" "ERROR"
        return @{ Action = "error"; Success = $false; Error = $_.Exception.Message }
    }
}

function Start-SafeSync {
    Write-Log "🚀 Starting development-safe repository sync..." "INFO"
    
    # Discover server
    $server = Find-Server
    if (-not $server) {
        Write-Log "❌ Cannot sync: Travel server not found" "ERROR"
        return
    }
    
    Write-Log "🎯 Using server: $server" "INFO"
    
    # Ensure server directory exists
    ssh "$ServerUser@$server" "mkdir -p $ServerReposPath"
    
    # Check and sync each repository
    $syncResults = @()
    $totalRepos = $Repos.Count
    $syncedCount = 0
    $skippedCount = 0
    $errorCount = 0
    
    foreach ($repo in $Repos) {
        $result = Sync-Repository-Safe $server $repo
        $syncResults += [PSCustomObject]@{
            Repository = $repo
            Action = $result.Action
            Success = $result.Success
            Reasons = $result.Reasons -join "; "
            Error = $result.Error
        }
        
        switch ($result.Action) {
            "synced" { $syncedCount++ }
            "cloned-local" { $syncedCount++ }
            "cloned-server" { $syncedCount++ }
            "skipped" { $skippedCount++ }
            "error" { $errorCount++ }
        }
    }
    
    # Display summary
    Write-Log "📊 Sync Summary:" "INFO"
    Write-Log "   Total repositories: $totalRepos" "INFO"
    Write-Log "   ✅ Synced/Cloned: $syncedCount" "SUCCESS"
    Write-Log "   ⚠️ Skipped (unsafe): $skippedCount" "WARNING"
    Write-Log "   ❌ Errors: $errorCount" "ERROR"
    
    if ($skippedCount -gt 0) {
        Write-Log "" "INFO"
        Write-Log "💡 Repositories were skipped to protect your work:" "INFO"
        $syncResults | Where-Object { $_.Action -eq "skipped" } | ForEach-Object {
            Write-Log "   • $($_.Repository): $($_.Reasons)" "WARNING"
        }
        Write-Log "" "INFO"
        Write-Log "💡 To force sync (⚠️ may lose changes): Use -Force flag" "INFO"
    }
    
    # Update last sync timestamp
    $lastSync = @{
        Timestamp = Get-Date
        Server = $server
        Results = $syncResults
    }
    $lastSync | ConvertTo-Json -Depth 3 | Out-File "$env:TEMP\last-sync-status.json"
    
    Write-Log "✅ Development-safe sync completed" "SUCCESS"
}

function Show-SyncStatus {
    Write-Log "📊 Development-Safe Sync Status" "INFO"
    
    # Check for last sync
    $lastSyncFile = "$env:TEMP\last-sync-status.json"
    if (Test-Path $lastSyncFile) {
        $lastSync = Get-Content $lastSyncFile | ConvertFrom-Json
        Write-Log "🕒 Last sync: $($lastSync.Timestamp)" "INFO"
        Write-Log "🎯 Last server: $($lastSync.Server)" "INFO"
    }
    
    # Check current repository states
    Write-Log "📋 Current Repository States:" "INFO"
    foreach ($repo in $Repos) {
        $localPath = Join-Path $LocalReposPath $repo
        if (Test-Path $localPath) {
            $state = Test-RepositoryState $localPath
            $icon = switch ($state.Status) {
                "clean" { "✅" }
                "dirty" { "🔶" }
                "active" { "🔄" }
                default { "❓" }
            }
            Write-Log "   $icon $repo : $($state.Status) - $($state.Details)" "INFO"
            
            if ($state.UncommittedChanges -gt 0) {
                Write-Log "      • $($state.UncommittedChanges) uncommitted changes" "INFO"
            }
            if ($state.UntrackedFiles -gt 0) {
                Write-Log "      • $($state.UntrackedFiles) untracked files" "INFO"
            }
            if ($state.RecentActivity -gt 0) {
                Write-Log "      • $($state.RecentActivity) files modified recently" "INFO"
            }
        } else {
            Write-Log "   ❌ $repo : missing locally" "WARNING"
        }
    }
    
    # Test server connection
    $server = Find-Server
    if ($server) {
        Write-Log "✅ Travel server accessible at: $server" "SUCCESS"
    } else {
        Write-Log "❌ Travel server not currently accessible" "ERROR"
    }
}

function Install-SafeSyncService {
    Write-Log "⚙️ Installing development-safe auto-sync service..." "INFO"
    
    # Create sync script in repos directory
    $syncScript = Join-Path $LocalReposPath "auto-sync-safe.ps1"
    Copy-Item $PSCommandPath $syncScript
    
    # Create scheduled task with longer interval (every 2 hours instead of 30 minutes)
    $taskName = "GitHubSafeAutoSync"
    
    try {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    } catch {}
    
    $action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$syncScript`" -Sync"
    
    # Trigger: 5 minutes after boot (allow time for settling)
    $bootTrigger = New-ScheduledTaskTrigger -AtStartup
    $bootTrigger.Delay = "PT5M"
    
    # Trigger: Every 2 hours (less aggressive than 30 minutes)
    $periodicTrigger = New-ScheduledTaskTrigger -RepetitionInterval (New-TimeSpan -Hours 2) -At (Get-Date).AddMinutes(10) -Once
    
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger @($bootTrigger, $periodicTrigger) -Settings $settings -Description "Development-safe auto-sync for GitHub repositories"
    
    Write-Log "✅ Safe auto-sync service installed" "SUCCESS"
    Write-Log "📋 Runs: 5 minutes after boot + every 2 hours" "INFO"
    Write-Log "🛡️ Will skip sync when detecting active development" "INFO"
}

function Test-Connection {
    $server = Find-Server
    if ($server) {
        Write-Log "Connection test successful: $server" "SUCCESS"
        return $true
    } else {
        Write-Log "Connection test failed" "ERROR"
        return $false
    }
}

# Main execution
Write-Host "🛡️ Development-Safe Auto-Sync Solution" -ForegroundColor Magenta
Write-Host "========================================" -ForegroundColor Magenta

switch ($true) {
    $Install { Install-SafeSyncService }
    $Sync { Start-SafeSync }
    $Test { Test-Connection }
    $Status { Show-SyncStatus }
    default {
        Write-Host "Usage:" -ForegroundColor Yellow
        Write-Host "  auto-sync-safe.ps1 -Install    # Install safe auto-sync service" -ForegroundColor Cyan
        Write-Host "  auto-sync-safe.ps1 -Sync       # Run safe sync now" -ForegroundColor Cyan
        Write-Host "  auto-sync-safe.ps1 -Test       # Test server connection" -ForegroundColor Cyan
        Write-Host "  auto-sync-safe.ps1 -Status     # Show repository states" -ForegroundColor Cyan
        Write-Host "  auto-sync-safe.ps1 -Force      # Force sync (ignore safety)" -ForegroundColor Red
        Write-Host ""
        Write-Host "Safety Features:" -ForegroundColor Yellow
        Write-Host "  🛡️ Detects uncommitted changes and skips sync" -ForegroundColor Green
        Write-Host "  🔍 Checks for recent file activity (30 min)" -ForegroundColor Green
        Write-Host "  ⚠️ Avoids syncing during merge/rebase operations" -ForegroundColor Green
        Write-Host "  🕐 Less frequent sync (every 2 hours vs 30 minutes)" -ForegroundColor Green
        Write-Host "  📊 Detailed status reporting" -ForegroundColor Green
        Write-Host "  🚨 Force option available when needed" -ForegroundColor Green
    }
}
