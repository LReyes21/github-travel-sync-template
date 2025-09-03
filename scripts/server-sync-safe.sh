#!/bin/bash
# Development-Safe Server Sync Script
# Checks for internet, only syncs clean repositories

LOG_FILE="/tmp/userver-sync-safe.log"
REPO_BASE="/home/luis/repositories"
GITHUB_USER="LReyes21"

# Repository list
REPOS=(
    "zimaboard-rescue" "zimaboard-rescue-example" "mmc-games-hub"
    "oracle-assistant" "obsidian-vault" "Areyto" "AdobeCC_Uninstall_Script"
    "PowerShell" "ubuntu-autoinstall"
)

log_message() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $message" | tee -a "$LOG_FILE"
}

check_internet() {
    if ping -c 1 -W 5 github.com &>/dev/null; then
        return 0
    elif ping -c 1 -W 5 8.8.8.8 &>/dev/null; then
        return 0
    else
        return 1
    fi
}

check_repo_safety() {
    local repo_path="$1"
    
    if [[ ! -d "$repo_path" ]]; then
        echo "missing"
        return
    fi
    
    cd "$repo_path" || return 1
    
    # Check for uncommitted changes
    local status_count=$(git status --porcelain 2>/dev/null | wc -l)
    local untracked_count=$(git ls-files --others --exclude-standard 2>/dev/null | wc -l)
    
    # Check for merge/rebase in progress
    if [[ -f ".git/MERGE_HEAD" ]] || [[ -d ".git/rebase-apply" ]] || [[ -d ".git/rebase-merge" ]]; then
        echo "in-progress"
        return
    fi
    
    # Check for recent activity (files modified in last 2 hours)
    local recent_files=$(find . -name ".git" -prune -o -type f -mmin -120 -print 2>/dev/null | wc -l)
    
    if [[ $status_count -gt 0 ]] || [[ $untracked_count -gt 0 ]]; then
        echo "dirty:$status_count:$untracked_count"
    elif [[ $recent_files -gt 5 ]]; then
        echo "active:$recent_files"
    else
        echo "clean"
    fi
}

sync_repository_safe() {
    local repo_name="$1"
    local repo_path="$REPO_BASE/$repo_name"
    
    log_message "INFO" "🔍 Checking $repo_name safety..."
    
    local safety_status=$(check_repo_safety "$repo_path")
    
    case "$safety_status" in
        "missing")
            log_message "INFO" "📥 Cloning $repo_name..."
            cd "$REPO_BASE" || return 1
            if gh repo clone "$GITHUB_USER/$repo_name" &>/dev/null; then
                log_message "SUCCESS" "✅ $repo_name cloned successfully"
                return 0
            else
                log_message "ERROR" "❌ Failed to clone $repo_name"
                return 1
            fi
            ;;
        "clean")
            log_message "SUCCESS" "✅ $repo_name is safe to sync"
            cd "$repo_path" || return 1
            
            # Try main branch first, then master
            if git pull origin main &>/dev/null || git pull origin master &>/dev/null; then
                log_message "SUCCESS" "📥 $repo_name synced successfully"
                return 0
            else
                log_message "ERROR" "❌ Failed to sync $repo_name"
                return 1
            fi
            ;;
        dirty:*)
            local modified=$(echo "$safety_status" | cut -d: -f2)
            local untracked=$(echo "$safety_status" | cut -d: -f3)
            log_message "WARNING" "⚠️ SKIPPING $repo_name - Has $modified modified and $untracked untracked files"
            return 1
            ;;
        active:*)
            local recent=$(echo "$safety_status" | cut -d: -f2)
            log_message "WARNING" "⚠️ SKIPPING $repo_name - Recent activity detected ($recent files modified in last 2 hours)"
            return 1
            ;;
        "in-progress")
            log_message "WARNING" "⚠️ SKIPPING $repo_name - Merge or rebase in progress"
            return 1
            ;;
        *)
            log_message "ERROR" "❓ Unknown status for $repo_name: $safety_status"
            return 1
            ;;
    esac
}

main() {
    log_message "INFO" "🛡️ Starting development-safe server sync..."
    
    # Check internet connectivity
    if ! check_internet; then
        log_message "ERROR" "❌ No internet connection, skipping sync"
        exit 1
    fi
    
    log_message "SUCCESS" "✅ Internet connection available"
    
    # Ensure base directory exists
    mkdir -p "$REPO_BASE"
    cd "$REPO_BASE" || exit 1
    
    # Initialize counters
    local total_repos=${#REPOS[@]}
    local synced_count=0
    local skipped_count=0
    local error_count=0
    local skipped_repos=()
    
    # Sync each repository
    for repo in "${REPOS[@]}"; do
        if sync_repository_safe "$repo"; then
            ((synced_count++))
        else
            local safety_status=$(check_repo_safety "$REPO_BASE/$repo")
            if [[ "$safety_status" == "clean" ]] || [[ "$safety_status" == "missing" ]]; then
                ((error_count++))
            else
                ((skipped_count++))
                skipped_repos+=("$repo")
            fi
        fi
    done
    
    # Display summary
    log_message "INFO" "📊 Server Sync Summary:"
    log_message "INFO" "   Total repositories: $total_repos"
    log_message "SUCCESS" "   ✅ Synced/Cloned: $synced_count"
    log_message "WARNING" "   ⚠️ Skipped (unsafe): $skipped_count"
    log_message "ERROR" "   ❌ Errors: $error_count"
    
    if [[ $skipped_count -gt 0 ]]; then
        log_message "INFO" ""
        log_message "INFO" "💡 Repositories skipped to protect server work:"
        for repo in "${skipped_repos[@]}"; do
            local safety_status=$(check_repo_safety "$REPO_BASE/$repo")
            log_message "WARNING" "   • $repo: $safety_status"
        done
    fi
    
    # Update last sync timestamp
    echo "{\"timestamp\": \"$(date -Iseconds)\", \"synced\": $synced_count, \"skipped\": $skipped_count, \"errors\": $error_count}" > /tmp/last-server-sync.json
    
    log_message "SUCCESS" "✅ Development-safe server sync completed"
}

# Run main function
main "$@"
