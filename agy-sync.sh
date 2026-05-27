#!/bin/bash

# Antigravity Session Sync Utility
# Automates synchronization of conversations, settings, keybindings, and artifacts across Macs using Git.

set -e

# --- Configuration & Paths ---
APP_NAME="Antigravity Sync"
SRC_DIR="$HOME/.gemini/antigravity-cli"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="$REPO_DIR/data" # default path

# Load sync-config.json if it exists to decouple public code from private data
CONFIG_FILE="$REPO_DIR/sync-config.json"
if [ -f "$CONFIG_FILE" ]; then
    CUSTOM_DIR=$(python3 -c "
import json, os
try:
    with open('$CONFIG_FILE') as f:
        data = json.load(f)
        d = data.get('data_dir', '')
        if d:
            print(os.path.expanduser(d))
except Exception:
    pass
" 2>/dev/null)
    if [ -n "$CUSTOM_DIR" ]; then
        DATA_DIR="$CUSTOM_DIR"
    fi
fi

# ANSI Colors for premium terminal output
COLOR_RESET="\033[0m"
COLOR_INFO="\033[1;34m"     # Blue
COLOR_SUCCESS="\033[1;32m"  # Green
COLOR_WARNING="\033[1;33m"  # Yellow
COLOR_ERROR="\033[1;31m"    # Red
COLOR_MUTED="\033[0;90m"    # Gray

# Print header
log_header() {
    echo -e "${COLOR_INFO}=== $APP_NAME: $1 ===${COLOR_RESET}"
}

log_success() {
    echo -e "${COLOR_SUCCESS}✔ $1${COLOR_RESET}"
}

log_warning() {
    echo -e "${COLOR_WARNING}⚠ $1${COLOR_RESET}"
}

log_error() {
    echo -e "${COLOR_ERROR}✘ Error: $1${COLOR_RESET}" >&2
}

log_step() {
    echo -e "${COLOR_MUTED}  → $1...${COLOR_RESET}"
}

# --- Pre-flight Checks ---
if [ ! -d "$SRC_DIR" ]; then
    log_error "Antigravity CLI directory not found at $SRC_DIR"
    log_error "Please make sure Antigravity CLI is installed before syncing."
    exit 1
fi

# Ensure data directory structure exists in target location
mkdir -p "$DATA_DIR/conversations"
mkdir -p "$DATA_DIR/brain"
mkdir -p "$DATA_DIR/implicit"

# Ensure DATA_DIR is inside a Git repository
if ! git -C "$DATA_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    log_header "Initializing Git Repository in Data Directory"
    git -C "$DATA_DIR" init
    log_success "Initialized local Git repository in $DATA_DIR"
fi

# --- Check Remote ---
HAS_REMOTE=false
if git -C "$DATA_DIR" remote | grep -q 'origin'; then
    HAS_REMOTE=true
fi

# --- Inline Python History Merger ---
merge_history_files() {
    local local_history="$1"
    local repo_history="$2"
    local merged_history="$3"

    python3 -c "
import json
import sys

def merge(file1, file2, output):
    history = {}
    
    # Helper to parse and load history
    def load_file(path):
        try:
            with open(path, 'r', encoding='utf-8') as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        data = json.loads(line)
                        cid = data.get('conversationId')
                        if cid:
                            if cid in history:
                                # Keep the one with the later timestamp
                                t1 = history[cid].get('timestamp', 0)
                                t2 = data.get('timestamp', 0)
                                if t2 > t1:
                                    history[cid] = data
                            else:
                                history[cid] = data
                    except Exception as e:
                        pass
        except FileNotFoundError:
            pass

    load_file(file1)
    load_file(file2)

    # Sort history chronologically by timestamp
    sorted_history = sorted(history.values(), key=lambda x: x.get('timestamp', 0))

    # Write output
    with open(output, 'w', encoding='utf-8') as f:
        for entry in sorted_history:
            f.write(json.dumps(entry, ensure_ascii=False) + '\n')

merge('$local_history', '$repo_history', '$merged_history')
"
}

# --- Core Synchronization Routine ---
sync_sessions() {
    log_header "Starting Sync Process"

    # 1. Back up local history.jsonl to temporary storage
    LOCAL_HIST_TMP="/tmp/agy_history_local.jsonl"
    if [ -f "$SRC_DIR/history.jsonl" ]; then
        log_step "Backing up local conversation history"
        cp "$SRC_DIR/history.jsonl" "$LOCAL_HIST_TMP"
    else
        touch "$LOCAL_HIST_TMP"
    fi

    # 2. Sync local files to target DATA_DIR using rsync (safe, fast, handles deletes)
    log_step "Staging conversations to target data directory"
    rsync -av --delete "$SRC_DIR/conversations/" "$DATA_DIR/conversations/" > /dev/null

    log_step "Staging transcripts and artifacts"
    rsync -av --delete \
          --exclude="scratch/" \
          --exclude="browser_recordings/" \
          --exclude="html_artifacts/" \
          --exclude="updater/" \
          "$SRC_DIR/brain/" "$DATA_DIR/brain/" > /dev/null

    log_step "Staging implicit sessions"
    if [ -d "$SRC_DIR/implicit" ]; then
        rsync -av --delete "$SRC_DIR/implicit/" "$DATA_DIR/implicit/" > /dev/null
    fi

    log_step "Staging configurations"
    [ -f "$SRC_DIR/settings.json" ] && cp "$SRC_DIR/settings.json" "$DATA_DIR/settings.json"
    [ -f "$SRC_DIR/keybindings.json" ] && cp "$SRC_DIR/keybindings.json" "$DATA_DIR/keybindings.json"

    # Reset data directory history file to HEAD to prevent merge conflicts during pull
    if [ -f "$DATA_DIR/history.jsonl" ] && git -C "$DATA_DIR" ls-files --error-unmatch "history.jsonl" >/dev/null 2>&1; then
        log_step "Resetting tracked history file to prepare for Git pull"
        git -C "$DATA_DIR" checkout HEAD -- "history.jsonl" > /dev/null 2>&1 || true
    fi

    # 3. Commit local staged files in data directory
    log_step "Committing local changes inside data directory"
    git -C "$DATA_DIR" add "conversations" "brain" "implicit" > /dev/null 2>&1
    [ -f "$DATA_DIR/settings.json" ] && git -C "$DATA_DIR" add "settings.json"
    [ -f "$DATA_DIR/keybindings.json" ] && git -C "$DATA_DIR" add "keybindings.json"

    # Create commit if there are changes
    if ! git -C "$DATA_DIR" diff-index --quiet HEAD -- 2>/dev/null; then
        git -C "$DATA_DIR" commit -m "Update session state: $(date '+%Y-%m-%d %H:%M:%S')" > /dev/null
        log_success "Staged and committed local updates inside data directory"
    else
        log_step "No changes detected in conversations or settings"
    fi

    # 4. Git Pull & Rebase (if remote is configured in the data directory)
    if [ "$HAS_REMOTE" = true ]; then
        # Check if the remote 'main' branch exists yet
        if git -C "$DATA_DIR" ls-remote --exit-code --heads origin main >/dev/null 2>&1; then
            log_step "Pulling latest sessions from remote repository"
            if ! git -C "$DATA_DIR" pull --rebase origin main; then
                log_error "Git pull failed. You may have a merge conflict."
                log_warning "Please resolve conflicts manually in $DATA_DIR, then rerun this script."
                exit 1
            fi
            log_success "Successfully pulled remote changes"
        else
            log_warning "Remote 'main' branch does not exist yet (first-time sync). Skipping pull."
        fi
    else
        log_warning "No Git remote 'origin' configured. Skipping remote pull/push."
    fi

    # 5. Smart merge history.jsonl
    log_step "Merging local and repository history logs"
    REPO_HIST_FILE="$DATA_DIR/history.jsonl"
    [ ! -f "$REPO_HIST_FILE" ] && touch "$REPO_HIST_FILE"
    
    MERGED_HIST_TMP="/tmp/agy_history_merged.jsonl"
    merge_history_files "$LOCAL_HIST_TMP" "$REPO_HIST_FILE" "$MERGED_HIST_TMP"

    # Copy merged history back to both repository and live application
    cp "$MERGED_HIST_TMP" "$REPO_HIST_FILE"
    cp "$MERGED_HIST_TMP" "$SRC_DIR/history.jsonl"

    # 6. Copy pulled data back to the live Antigravity application directory
    log_step "Updating live Antigravity directory with synced files"
    rsync -av --delete "$DATA_DIR/conversations/" "$SRC_DIR/conversations/" > /dev/null
    rsync -av --delete \
          --exclude="scratch/" \
          --exclude="browser_recordings/" \
          --exclude="html_artifacts/" \
          --exclude="updater/" \
          "$DATA_DIR/brain/" "$SRC_DIR/brain/" > /dev/null
    
    if [ -d "$DATA_DIR/implicit" ]; then
        rsync -av --delete "$DATA_DIR/implicit/" "$SRC_DIR/implicit/" > /dev/null
    fi

    [ -f "$DATA_DIR/settings.json" ] && cp "$DATA_DIR/settings.json" "$SRC_DIR/settings.json"
    [ -f "$DATA_DIR/keybindings.json" ] && cp "$DATA_DIR/keybindings.json" "$SRC_DIR/keybindings.json"

    # 7. Commit the merged history and push to remote
    log_step "Finalizing repository state"
    git -C "$DATA_DIR" add "history.jsonl" > /dev/null 2>&1
    
    if ! git -C "$DATA_DIR" diff-index --quiet HEAD -- 2>/dev/null; then
        git -C "$DATA_DIR" commit -m "Merge history logs: $(date '+%Y-%m-%d %H:%M:%S')" > /dev/null
    fi

    if [ "$HAS_REMOTE" = true ]; then
        log_step "Pushing updated session state to remote"
        git -C "$DATA_DIR" push origin main > /dev/null 2>&1
        log_success "Pushed all synced changes to remote repository"
    fi

    # Cleanup temp files
    rm -f "$LOCAL_HIST_TMP" "$MERGED_HIST_TMP"

    log_success "Synchronization completed successfully!"
}

# --- Show Sync Status ---
show_status() {
    log_header "Current Session Sync Status"
    echo -e "Antigravity CLI Config: ${COLOR_INFO}$SRC_DIR${COLOR_RESET}"
    echo -e "Target Data Directory:  ${COLOR_INFO}$DATA_DIR${COLOR_RESET}"
    
    local conv_count=$(find "$SRC_DIR/conversations" -name "*.pb" | wc -l | tr -d ' ')
    local history_count=$(wc -l < "$SRC_DIR/history.jsonl" 2>/dev/null || echo 0)
    
    echo -e "Local Conversations:    ${COLOR_SUCCESS}$conv_count sessions${COLOR_RESET}"
    echo -e "Local History Log:      ${COLOR_SUCCESS}$history_count entries${COLOR_RESET}"

    if [ "$HAS_REMOTE" = true ]; then
        local remote_url=$(git -C "$DATA_DIR" remote get-url origin)
        echo -e "Git Remote in Data Dir: ${COLOR_SUCCESS}origin ($remote_url)${COLOR_RESET}"
        
        # Check if behind remote
        git -C "$DATA_DIR" fetch origin main > /dev/null 2>&1 || true
        local local_hash=$(git -C "$DATA_DIR" rev-parse HEAD)
        local remote_hash=$(git -C "$DATA_DIR" rev-parse origin/main 2>/dev/null || echo "")
        
        if [ -n "$remote_hash" ] && [ "$local_hash" != "$remote_hash" ]; then
            if git -C "$DATA_DIR" merge-base --is-ancestor HEAD origin/main; then
                echo -e "Sync State:             ${COLOR_WARNING}Out of Date (Behind Remote). Run sync to update.${COLOR_RESET}"
            elif git -C "$DATA_DIR" merge-base --is-ancestor origin/main HEAD; then
                echo -e "Sync State:             ${COLOR_INFO}Ahead of Remote. Run sync to push.${COLOR_RESET}"
            else
                echo -e "Sync State:             ${COLOR_WARNING}Diverged from Remote. Run sync to merge.${COLOR_RESET}"
            fi
        else
            echo -e "Sync State:             ${COLOR_SUCCESS}Up to Date with Remote${COLOR_RESET}"
        fi
    else
        echo -e "Git Remote in Data Dir: ${COLOR_WARNING}No remote configured (local-only sync)${COLOR_RESET}"
        echo -e "Tip: Add a private git remote to your target data directory to sync across Macs:"
        echo -e "     ${COLOR_MUTED}git -C \"$DATA_DIR\" remote add origin <private-git-repo-url>${COLOR_RESET}"
    fi
}

# --- CLI Router ---
case "$1" in
    sync)
        sync_sessions
        ;;
    status)
        show_status
        ;;
    *)
        echo "Usage: $0 {sync|status}"
        echo ""
        echo "Commands:"
        echo "  sync     Perform synchronization (Pull -> Smart Merge -> Push)"
        echo "  status   Show current local session status and Git remote alignment"
        echo ""
        exit 1
        ;;
esac
