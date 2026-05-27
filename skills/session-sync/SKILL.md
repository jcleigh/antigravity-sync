---
name: session-sync
description: Specialized skill to synchronize Antigravity sessions, configurations, keybindings, and conversation histories across Macs.
---

# Session Sync Skill

This skill allows the Antigravity agent to understand, verify, and run the `agy-sync.sh` script to keep conversation history, settings, keybindings, and transcripts synchronized across multiple machines.

## Trigger Guidance

Invoke this skill whenever the user asks to:
*   Synchronize, back up, or restore their Antigravity sessions.
*   Configure syncing between multiple computers or Macs.
*   Resolve Git merge conflicts in `history.jsonl` or settings.
*   Check sync alignment or remote status.

---

## Agent Guidelines

When executing tasks related to session synchronization:

### 1. Verification & Status Checks
*   **Action:** Propose running `./agy-sync.sh status` to check the local conversation count, history log size, and alignment with the configured private Git remote.
*   **Command:** 
    ```bash
    ./agy-sync.sh status
    ```

### 2. Performing Synchronizations
*   **Action:** When the user requests a sync, propose running `./agy-sync.sh sync`.
*   **Workflow:** Explain that the script performs a secure, multi-stage, conflict-free synchronization:
    1.  Stages active configurations and `.pb` files.
    2.  Pulls updates from the private remote repository.
    3.  Runs an inline Python merger to combine local and remote conversation indices cleanly by timestamp.
    4.  Updates the live `.gemini/antigravity-cli/` application directory.
    5.  Commits and pushes the final combined state back to the private remote.
*   **Command:**
    ```bash
    ./agy-sync.sh sync
    ```

### 3. Decoupled Path Configurations
*   If the user wishes to host the repository publicly while keeping their data secure:
    *   Instruct them to create `sync-config.json` in the root of the repository.
    *   Confirm that `sync-config.json` and the default `data/` folder are listed in `.gitignore` to prevent leaks.
    *   Guide them to point `"data_dir"` to a secure, private folder:
        ```json
        {
          "data_dir": "/Users/username/projects/private-sync-data"
        }
        ```

### 4. Handling Conflicts
*   If the script reports a conflict during pull, check if it's a standard text merge conflict on files like `settings.json` or `keybindings.json`.
*   Guide the user to the target data folder to resolve the conflicts manually, then rerun the sync script.
