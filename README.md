<div align="center">

<img src="docs/icon.png" width="128" alt="beads-mac icon">

# beads-mac

**A genuinely native macOS app for the [beads](https://github.com/gastownhall/beads) issue tracker.**

SwiftUI and AppKit only — no Electron, no Tauri, no embedded browser. The whole binary is 1.6 MB
and links against nothing but Apple system frameworks.

[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-black)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange)](https://swift.org)
[![Licence](https://img.shields.io/badge/licence-GPL--3.0-blue)](LICENSE)
[![Release](https://img.shields.io/github/v/release/SyedTayyabUlMazhar/beads-mac?include_prereleases)](https://github.com/SyedTayyabUlMazhar/beads-mac/releases)

</div>

---

<img src="docs/screenshot-details.png" alt="Issue list and detail pane">

## Why

`bd` is excellent, but reading a 700-issue dependency graph in a terminal is hard, and every
other GUI for it is a web app in a desktop wrapper. beads-mac is a real Cocoa app: it launches
instantly, uses native tables, menus and keyboard handling, and respects light and dark mode.

It does not reimplement beads. It shells out to your existing `bd` binary, so the database stays
exactly where it is and keeps working with every other beads tool.

## Features

- **Three-column browser** — filters, issue list, detail pane.
- **Instant search** over id, title, description, notes, assignee and labels.
- **Filters** by status, type, priority, assignee, and *ready* (nothing it depends on is still
  open), with live counts; sort by any field.
- **Full editing** — title, description, acceptance criteria, notes, status, priority, type and
  assignee; close and reopen with a reason; append notes; read and write comments.
- **Create issues**, standalone or as a child of the selected one.
- **Link and unlink dependencies** — blocks, parent/child, related, tracks, discovered-from.
- **Board** — a column per status, in workflow order (to do, in flight, done, parked), with
  drag and drop between columns to change status. The sidebar filters apply, status filters
  pick the columns, and clicking a card opens it in an inspector.
- **Visual dependency graph** with pan, zoom and click-to-select, scoped to the neighbourhood of
  the selected issue, everything linked, or your current filter.
- **Custom statuses** — create, recategorise and remove your own statuses from the app.
  They are written to bd's own `status.custom`, so every beads tool sees them, not just
  this app.
- **Multiple workspaces** — point it at any directory containing `.beads`, switch with ⌘O.

<img src="docs/screenshot-graph.png" alt="Dependency graph view">

## Requirements

- macOS 14 (Sonoma) or later, Apple silicon or Intel.
- The [`bd`](https://github.com/gastownhall/beads) binary installed. The app looks in
  `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`, and finally on your login
  shell's `PATH`.
- Xcode 15 or later, only if you build from source.

## Install

### Download a release

Grab `BeadsApp.app.zip` from the [latest release](https://github.com/SyedTayyabUlMazhar/beads-mac/releases),
unzip it, and move it to `/Applications`.

The app is ad-hoc signed but **not notarised by Apple**, because notarisation requires a paid
Developer Program membership. macOS will therefore refuse to open it on the first try. This is
expected for unsigned open-source apps. Either:

```sh
# Right-click the app in Finder, choose Open, then confirm in the dialog.
# Or remove the quarantine flag yourself:
xattr -d com.apple.quarantine /Applications/BeadsApp.app
```

If you would rather not trust a binary from a stranger, build from source — it takes about ten
seconds.

### Build from source

```sh
git clone https://github.com/SyedTayyabUlMazhar/beads-mac.git
cd beads-mac
./bundle.sh --run        # builds dist/BeadsApp.app and launches it
```

`./bundle.sh` alone builds without launching; `--debug` uses the debug configuration. The icon is
generated from source on first build. `Package.swift` also opens directly in Xcode.

## Try it without touching real data

```sh
scripts/seed-demo-workspace.sh ~/beads-demo
```

This creates a throwaway beads workspace with 27 synthetic issues, three epics and a realistic
web of dependencies. Open it in the app with ⌘O. The screenshots above are from exactly this
workspace.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N | New issue |
| ⌘R | Reload from `bd` |
| ⌘O | Choose workspace |
| ⌘F | Focus search |

## How it works

`bd` costs roughly 1.4 s per invocation, almost entirely Dolt start-up — fetching a *single*
issue takes longer than dumping the entire database. So the app does not query per view:

- **Load once, index, serve from memory.** The whole workspace arrives via
  `bd list --all --json --limit 0` and is held in RAM. Search, filtering, sorting and graph
  layout run against that copy and never touch `bd` again.
- **Writes are optimistic.** A change applies to the in-memory copy immediately so the UI never
  waits, then the `bd` command runs and a reload reconciles. On failure the reload discards the
  guess and `bd`'s own stderr is shown.
- **The graph is one Canvas draw pass**, culled to the viewport, with labels skipped below a
  readable zoom.

Measured on a real 741-issue workspace:

| Step | Time |
|---|---|
| `bd` fetch | ~1,400 ms |
| JSON decode (741 issues) | 72 ms |
| Graph layout (221 nodes, 306 edges) | 1 ms |
| Search / filter / sort | in-memory, imperceptible |

Every `bd` call passes `-C <workspace>`, so the app never depends on its own working directory.

### Custom statuses

beads supports statuses beyond the built-in five via `bd config set status.custom`, which
takes one comma-separated value of `name:category` pairs — categories being `active`, `wip`,
`done` and `frozen`. Adding one is therefore a read-modify-write of the whole list, which the
**Manage Statuses** sheet (toolbar → folder menu) does for you.

The status list is read from `bd statuses`, not inferred from the issues that happen to be
loaded, so a status appears in the sidebar and the pickers the moment it is created, before
anything has been moved into it. A status that issues still use but bd no longer defines stays
visible too, so removing one never hides the issues left behind in it.

### Two quirks worth knowing

**Shapes differ between commands.** `bd list` reports `priority` as a number while `bd show`
reports it as a string, and most fields are absent on some issues. A survey of 741 real issues found `description` on 727, `assignee` on
465, `notes` on 205, `labels` on 5. The decoder tolerates both shapes and treats everything
beyond id, title, status, priority and type as optional.

**`config unset status.custom` does not clear custom statuses.** It reports success, and
`bd config get` then says the key is not set, but `bd statuses` keeps returning the removed
status. Writing an empty value with `bd config set status.custom ""` clears both. The app
takes the second route when you remove the last custom status.

## Self-test

The app can exercise its whole data stack headlessly — locating `bd`, loading and decoding a
workspace, building the indices, laying out the graph, and checking for dropped or overlapping
nodes:

```sh
BEADSAPP_SMOKE=~/beads-demo .build/arm64-apple-macosx/release/BeadsApp
```

It prints timings and exits 0 when healthy. Useful when `bd` changes its output.

## Project layout

```
Sources/BeadsApp/
  App.swift              @main, workspace resolution, menu commands
  Models/Issue.swift     the data model and its tolerant decoder
  Services/BeadsCLI.swift  the bd process layer
  Services/SmokeTest.swift headless self-test
  Store/                 in-memory store, indices, filtering, mutations
  Graph/GraphLayout.swift layered graph layout
  Views/                 SwiftUI views
Design/                  icon generator (the icon is drawn in code, not an image file)
scripts/                 demo workspace seeder
```

## Contributing

Issues and pull requests are welcome. There is no CI gate beyond a clean build:

```sh
swift build -c release    # must produce zero errors and zero warnings
./bundle.sh               # must produce a launchable app
BEADSAPP_SMOKE=~/beads-demo .build/arm64-apple-macosx/release/BeadsApp   # must exit 0
```

## Related projects

beads has a healthy ecosystem; pick whichever fits how you work.

- [beads_viewer](https://github.com/Dicklesworthstone/beads_viewer) — graph-aware TUI with
  PageRank and critical path.
- [perles](https://github.com/zjrosen/perles) — BQL search and kanban TUI.
- [bead-me-up-scotty](https://github.com/brendan-appstart/bead-me-up-scotty) — local web UI.
- [BeadSpec](https://github.com/boardthatpowder/BeadSpec) — desktop GUI built with Tauri.
- [maggie](https://github.com/mulgadc/maggie) — lightweight web UI.

beads-mac's niche is being a plain Cocoa app with no web runtime anywhere in the stack.

## Licence

[GPL-3.0](LICENSE) © 2026 Syed Tayyab Ul Mazhar.

beads itself is a separate project by its own authors; this app only invokes its CLI.
