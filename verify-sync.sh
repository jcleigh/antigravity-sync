#!/bin/bash

# Antigravity Sync Validation Script
# Tests the core Python history.jsonl merging and sorting logic to ensure data integrity.

set -e

# Setup color codes
COLOR_RESET="\033[0m"
COLOR_INFO="\033[1;34m"
COLOR_SUCCESS="\033[1;32m"
COLOR_ERROR="\033[1;31m"

echo -e "${COLOR_INFO}=== Starting History Merger Validation ===${COLOR_RESET}"

# Create temp mock files
MOCK_LOCAL="/tmp/mock_history_local.jsonl"
MOCK_REPO="/tmp/mock_history_repo.jsonl"
MOCK_MERGED="/tmp/mock_history_merged.jsonl"

# Cleanup any previous runs
rm -f "$MOCK_LOCAL" "$MOCK_REPO" "$MOCK_MERGED"

# 1. Write Mock Local History (with conversation A and C)
cat << 'EOF' > "$MOCK_LOCAL"
{"display":"First conversation on Mac 1","timestamp":1000,"workspace":"/Users/username/projects/proj1","conversationId":"conv_A"}
{"display":"Third conversation on Mac 1","timestamp":3000,"workspace":"/Users/username/projects/proj2","conversationId":"conv_C"}
EOF

# 2. Write Mock Repo History (with conversation A and B)
cat << 'EOF' > "$MOCK_REPO"
{"display":"First conversation on Mac 2","timestamp":1050,"workspace":"/Users/username/projects/proj1","conversationId":"conv_A"}
{"display":"Second conversation on Mac 2","timestamp":2000,"workspace":"/Users/username/projects/proj3","conversationId":"conv_B"}
EOF

echo -e "  → Created mock history files for local and repository."

# 3. Define inline python merge logic identical to agy-sync.sh
merge_history_files() {
    local local_history="$1"
    local repo_history="$2"
    local merged_history="$3"

    python3 -c "
import json
import sys

def merge(file1, file2, output):
    history = {}
    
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

    with open(output, 'w', encoding='utf-8') as f:
        for entry in sorted_history:
            f.write(json.dumps(entry, ensure_ascii=False) + '\n')

merge('$local_history', '$repo_history', '$merged_history')
"
}

# 4. Run the merge
echo -e "  → Executing Python merge routine..."
merge_history_files "$MOCK_LOCAL" "$MOCK_REPO" "$MOCK_MERGED"

# 5. Read and verify merged file content
echo -e "  → Verifying merged output..."

LINE_COUNT=$(wc -l < "$MOCK_MERGED" | tr -d ' ')
if [ "$LINE_COUNT" -ne 3 ]; then
    echo -e "${COLOR_ERROR}✘ Validation Failed: Merged file should have exactly 3 entries. Found $LINE_COUNT.${COLOR_RESET}"
    exit 1
fi
echo -e "${COLOR_SUCCESS}✔ Success: Merged history has correct deduplicated count (3 entries).${COLOR_RESET}"

L1=$(sed -n '1p' "$MOCK_MERGED")
L2=$(sed -n '2p' "$MOCK_MERGED")
L3=$(sed -n '3p' "$MOCK_MERGED")

python3 -c "
import json

l1 = json.loads('''$L1''')
l2 = json.loads('''$L2''')
l3 = json.loads('''$L3''')

assert l1['conversationId'] == 'conv_A', 'Line 1 is not conv_A'
assert l1['timestamp'] == 1050, 'conv_A did not keep the higher timestamp'

assert l2['conversationId'] == 'conv_B', 'Line 2 is not conv_B'
assert l2['timestamp'] == 2000, 'conv_B timestamp is wrong'

assert l3['conversationId'] == 'conv_C', 'Line 3 is not conv_C'
assert l3['timestamp'] == 3000, 'conv_C timestamp is wrong'

print('All assertions passed successfully!')
"

echo -e "${COLOR_SUCCESS}✔ Success: Order is correct (conv_A @ 1050 -> conv_B @ 2000 -> conv_C @ 3000).${COLOR_RESET}"
echo -e "${COLOR_SUCCESS}✔ Success: Duplicate resolution correctly kept the newest record.${COLOR_RESET}"

# Cleanup
rm -f "$MOCK_LOCAL" "$MOCK_REPO" "$MOCK_MERGED"
echo -e "${COLOR_SUCCESS}=== All Validation Tests Passed Successfully! ===${COLOR_RESET}"
