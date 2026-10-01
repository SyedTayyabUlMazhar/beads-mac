#!/bin/bash
# Creates a throwaway beads workspace with synthetic issues, so you can try the app
# without pointing it at real work. Usage: scripts/seed-demo-workspace.sh [directory]
set -euo pipefail

DIR="${1:-$HOME/beads-demo}"
BD="$(command -v bd || echo "$HOME/.local/bin/bd")"
[ -x "$BD" ] || { echo "bd not found; install beads first" >&2; exit 1; }

mkdir -p "$DIR"
cd "$DIR"
[ -d .git ] || git init -q
[ -d .beads ] || BD_NON_INTERACTIVE=1 "$BD" init --non-interactive >/dev/null

new() { "$BD" -C "$DIR" create "$1" --type "$2" --priority "$3" --silent "${@:4}" | tail -1; }

EPIC_SYNC=$(new "Offline sync engine" epic 1 -d "Make every note readable and editable with no network, and reconcile without losing edits.")
EPIC_EDITOR=$(new "Rich text editor" epic 2 -d "Replace the plain textarea with a structured document editor.")
EPIC_SEARCH=$(new "Full-text search" epic 2 -d "Search across every note, including attachments, fast enough to feel instant.")

CRDT=$(new "Choose a CRDT library for note bodies" decision 1 --parent "$EPIC_SYNC" -d "Compared Yjs, Automerge and a hand-rolled LWW register. Yjs wins on bundle size and maturity.")
QUEUE=$(new "Durable outbound change queue" task 1 --parent "$EPIC_SYNC" -d "Writes must survive a crash before they reach the server.")
MERGE=$(new "Merge remote changes without clobbering local edits" task 0 --parent "$EPIC_SYNC" -d "The failure everyone reports: two devices edit the same note, one loses a paragraph.")
CONFLICT=$(new "Conflict banner with side-by-side diff" task 2 --parent "$EPIC_SYNC" -d "When automatic merge is not safe, show both versions rather than guessing.")
RETRY=$(new "Exponential backoff on sync failure" chore 3 --parent "$EPIC_SYNC" -d "A flapping connection currently retries in a tight loop and drains the battery.")
CLOCK=$(new "Device clock skew corrupts ordering" bug 0 --parent "$EPIC_SYNC" -d "A device an hour ahead makes its edits sort last forever.")

SCHEMA=$(new "Document schema and node types" task 1 --parent "$EPIC_EDITOR" -d "Paragraphs, headings, lists, code blocks, checkboxes.")
TOOLBAR=$(new "Formatting toolbar" task 2 --parent "$EPIC_EDITOR" -d "Shows only the actions valid for the current selection.")
PASTE=$(new "Paste from Word drops list nesting" bug 2 --parent "$EPIC_EDITOR" -d "Nested lists flatten to a single level on paste.")
MARKDOWN=$(new "Markdown shortcuts while typing" feature 3 --parent "$EPIC_EDITOR" -d "Typing '## ' turns the line into a heading.")
UNDO=$(new "Undo stack survives a sync round trip" task 1 --parent "$EPIC_EDITOR" -d "A remote change currently wipes local undo history.")

INDEX=$(new "Incremental index on write" task 1 --parent "$EPIC_SEARCH" -d "Reindexing the whole corpus on every keystroke does not scale past a few hundred notes.")
TOKENIZE=$(new "Tokeniser for mixed-script notes" task 2 --parent "$EPIC_SEARCH" -d "CJK text currently indexes as one enormous token.")
RANKING=$(new "Rank recent and pinned notes higher" feature 3 --parent "$EPIC_SEARCH" -d "Pure relevance buries the note you touched five minutes ago.")
ATTACH=$(new "Index text inside PDF attachments" feature 4 --parent "$EPIC_SEARCH" -d "Nice to have once the core index is stable.")

ONBOARD=$(new "First-run onboarding flow" feature 2 -d "Three screens: import, sync, done.")
SHORTCUT=$(new "Global quick-capture shortcut" feature 2 -d "Capture a note from anywhere without focusing the app.")
EXPORT=$(new "Export a notebook to Markdown" feature 3 -d "Directory of .md files plus an attachments folder.")
A11Y=$(new "VoiceOver labels on the note list" task 1 -d "Rows currently announce as unlabelled buttons.")
DARK=$(new "Dark mode contrast fails WCAG AA" bug 2 -d "Secondary text on the note list measures 3.1:1.")
CRASH=$(new "Crash opening a note with a 40MB image" bug 0 -d "Decoding happens on the main thread with no downsampling.")
MEMORY=$(new "Memory grows while scrolling a long notebook" bug 1 -d "Row views are retained after they scroll out of view.")
PREFS=$(new "Preferences window" task 3 -d "Account, sync, editor and shortcuts panes.")
TELEMETRY=$(new "Opt-in crash reporting" chore 3 -d "Off by default, with a clear explanation of what is sent.")

link() { "$BD" -C "$DIR" link "$1" "$2" --type "${3:-blocks}" >/dev/null; }
link "$MERGE" "$CRDT"
link "$MERGE" "$QUEUE"
link "$CONFLICT" "$MERGE"
link "$CLOCK" "$CRDT"
link "$UNDO" "$CRDT"
link "$TOOLBAR" "$SCHEMA"
link "$MARKDOWN" "$SCHEMA"
link "$PASTE" "$SCHEMA"
link "$RANKING" "$INDEX"
link "$ATTACH" "$INDEX"
link "$TOKENIZE" "$INDEX"
link "$EXPORT" "$SCHEMA"
link "$ONBOARD" "$QUEUE"
link "$MEMORY" "$CRASH"

state() { "$BD" -C "$DIR" update "$1" --status "$2" >/dev/null; }
state "$CRDT" closed
state "$QUEUE" closed
state "$SCHEMA" closed
state "$INDEX" in_progress
state "$MERGE" in_progress
state "$CLOCK" in_progress
state "$CRASH" in_progress
state "$A11Y" closed
state "$DARK" in_progress

assign() { "$BD" -C "$DIR" assign "$1" "$2" >/dev/null; }
assign "$MERGE" "dana"
assign "$INDEX" "rui"
assign "$CRASH" "dana"
assign "$CLOCK" "sam"
assign "$DARK" "rui"

"$BD" -C "$DIR" note "$MERGE" "Reproduced with two simulators editing the same paragraph. The lost edit is always the one whose vector clock arrives second." >/dev/null
"$BD" -C "$DIR" comment "$MERGE" "Yjs handles this natively once the transaction boundary is per-paragraph rather than per-note." >/dev/null

echo "Seeded $("$BD" -C "$DIR" count) issues in $DIR"
echo "Open it in the app with ⌘O, or: defaults write dev.local.beadsapp beadsWorkspacePath -string \"$DIR\""
