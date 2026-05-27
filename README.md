# Antigravity Session Sync Utility 🌌

An elegant, conflict-free synchronization utility to safely sync your **Antigravity CLI & IDE sessions, settings, custom keybindings, and conversation transcripts** across multiple Macs.

Released under the **MIT License**. Feel free to share, fork, and contribute!

---

## 🔒 Open Source & Security Architecture

To keep this codebase public and open-source on GitHub while protecting your private conversation data, this utility uses a **decoupled architecture**:

1.  **Public Script Repository:** Contains only the generic shell scripts (`agy-sync.sh`), documentation, and licensing.
2.  **Private Sync Data Store:** Your actual private data (transcripts, conversation states, and configuration logs) is kept in a separate target directory. This target directory is managed as a completely **private Git repository** or an encrypted cloud drive folder.
3.  **Strict Ignores:** The local `.gitignore` is pre-configured to block any accidental tracking of credentials, key files, `.env` formats, or local metadata.

---

## 🧠 AI Agent Integration (Antigravity SKILL)

This repository includes a native **Antigravity SKILL** inside the [skills/session-sync/](skills/session-sync/) directory. 

By equipping your Antigravity agent with this skill, the agent will **automatically understand the synchronization logic** and can check your sync status, run backups, pull updates, or resolve conflicts on your behalf during pair programming sessions!

### How to Install the Skill
Symlink or copy the `session-sync` skill folder directly into your local Antigravity installation:

```bash
# Symlink the skill folder (replace with your local paths)
ln -s /Users/YOUR_USERNAME/projects/antigravity-sync/skills/session-sync ~/.gemini/antigravity-cli/skills/session-sync
```

Once linked, your Antigravity agent will immediately recognize requests like *"Sync my session"* or *"Check my sync status"* and execute the commands safely.

---

## 🚀 Setup Instructions

### Step 1: Clone the Public Script Repository
Clone this repository to your primary Mac:
```bash
git clone https://github.com/YOUR_USERNAME/antigravity-sync.git /Users/YOUR_USERNAME/projects/antigravity-sync
cd /Users/YOUR_USERNAME/projects/antigravity-sync
```

### Step 2: Create Your Private Data Repository
1. On GitHub/GitLab, create a **NEW** repository called `antigravity-sync-private-data`.
2. > [!IMPORTANT]
   > Make sure the repository visibility is set to **PRIVATE**. Your conversation logs, code paths, and workspace references contain private data.

### Step 3: Decouple & Configure
Create a `sync-config.json` file in the root of the script folder. This file is ignored by Git and tells the script where to store your private sync data.

You can point it to a folder in your workspace, or directly to an iCloud/Dropbox folder:

```json
{
  "data_dir": "/Users/YOUR_USERNAME/projects/antigravity-sync-private-data"
}
```

*Note: You can also keep the default `"data_dir": "/Users/YOUR_USERNAME/projects/antigravity-sync/data"` (which is ignored by the parent repository), but you will need to initialize a separate private Git repo inside that directory.*

### Step 4: First Sync on Mac 1 (Source)
If your target directory is a new, empty private repository:

```bash
# Ensure the private data folder exists
mkdir -p /Users/YOUR_USERNAME/projects/antigravity-sync-private-data

# Initialize the private repository inside the data folder
git -C /Users/YOUR_USERNAME/projects/antigravity-sync-private-data init
git -C /Users/YOUR_USERNAME/projects/antigravity-sync-private-data remote add origin git@github.com:YOUR_USERNAME/antigravity-sync-private-data.git
git -C /Users/YOUR_USERNAME/projects/antigravity-sync-private-data branch -M main

# Run your first sync!
./agy-sync.sh sync
```
The script will stage your live Antigravity sessions into the private data directory, perform a smart merge on your history, and securely push it to your private repository!

### Step 5: Setup on Mac 2
On your second Mac:
1. Clone the public script repository to `/Users/YOUR_USERNAME/projects/antigravity-sync`.
2. Clone your **private data repository** to `/Users/YOUR_USERNAME/projects/antigravity-sync-private-data`.
3. Create the `sync-config.json` pointing to `/Users/YOUR_USERNAME/projects/antigravity-sync-private-data`.
4. Run the sync:
   ```bash
   ./agy-sync.sh sync
   ```

---

## ⚡ Automation & Zsh Shortcuts

To make synchronization effortless, add these aliases to your `~/.zshrc`:

```bash
# Quick sync command
alias agysync="/Users/YOUR_USERNAME/projects/antigravity-sync/agy-sync.sh sync"
alias agystat="/Users/YOUR_USERNAME/projects/antigravity-sync/agy-sync.sh status"

# Auto-sync command wrapper (syncs before and after running agy)
agy() {
    /Users/YOUR_USERNAME/projects/antigravity-sync/agy-sync.sh sync
    command agy "$@"
    /Users/YOUR_USERNAME/projects/antigravity-sync/agy-sync.sh sync
}
```

---

## ⚖ License

This project is licensed under the **MIT License** - see the [LICENSE](LICENSE) file for details.
