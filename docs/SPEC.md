# Bonk: v1 Spec

A personal macOS tool for accounting for a working day across several projects and admin work, and for capturing thoughts to deal with later. Terms in **bold** are defined in [GLOSSARY.md](../GLOSSARY.md).

## Goals

- At the end of the day, every work hour can be accounted for at roughly one-hour granularity.
- Capturing an **Entry** or a **Thought** takes one hotkey, a line of text, and Return.
- After a break or overnight, the **Resume** answers "where was I?" without searching anything.
- The data is plain markdown that the user, the CLI and Claude can all read and write.

## Non-goals (v1)

- Precise time tracking, timers, or billing.
- iOS app or any backend. Sync comes only from where the data folder lives.
- Inline editing of past Entries (the user edits the day file instead).
- Sending Thoughts to other tools (GitHub issues, `.scratch/` tickets, Drafts).
- Git hooks that create Entries automatically.
- Pull-request **Hints** via `gh` (second step after v1, see Hints).
- App Store release, onboarding, monetization.

## Platform

- macOS, SwiftUI `MenuBarExtra` app. It launches at login by default and has no Dock icon.
- Swift CLI `bonk`.
- `BonkCore` Swift package: domain logic and the markdown format, built test-first with Swift Testing. The app and the CLI both depend on it, so the format has one parser.
- Project generated with XcodeGen (`project.yml` is the source of truth), the same layout as 800g.

## Core loop

1. During work hours, when 60 minutes have passed since the last Entry (not counting **Away** time), a **Bonk** fires.
2. A Bonk changes the menu-bar icon and posts a system notification. It never takes keyboard focus. Clicking either opens the capture panel.
3. The user types what they have been working on, picks a **Project** (defaults to the last used), and presses Return. That creates an Entry and resets the clock.
4. The user can **Snooze** a Bonk for 15, 30 or 60 minutes.
5. Entries can also be made at any time from the hotkey or the CLI. Any Entry resets the clock.

## Capture panel

- Opened by the global hotkey (default ⌃⌥Space), by clicking a Bonk, or from the menu-bar menu.
- One text field. Tab toggles between **Entry** mode and **Thought** mode.
- Entry mode: Project required, default is the last used Project, changeable with one keystroke (type-to-filter picker). Text may be blank ("still on it").
- Thought mode: Project optional.
- When a Bonk opens the panel it also shows:
  - Any Away period since the last Entry, with a choice to log it as part of this Entry or leave it Away.
  - Any **Gap** since the last Entry. The Entry covers it by default ("since 11:00 you were…").
  - Hints for the period the Entry covers.
  - The Resume, if this is the first Bonk of the day or the user has been Away for more than 2 hours.

## Domain rules

### Entries and time

- An Entry looks back: it covers the time from the previous Entry (or the end of the last Away period, if later) up to the Entry's own time.
- The first Entry of a day covers time from the start of work hours, or from the first time the Mac was active that day, whichever is later. The first activity is read from the day file: an overnight Away period is recorded from 00:00 in the day it ended, so its end is when the Mac was first used.
- On a day off (outside the work-hours weekdays) the first Entry covers from the first activity. If that isn't known (no Away from 00:00, e.g. only the CLI was used), the first Entry covers nothing; later Entries count as usual.
- Rough time per Project = the sum of what its Entries cover, rounded to the nearest 15 minutes for display.
- **Away**: the Mac locked or idle for more than 15 minutes. The app records each Away period in the day file. Away time is excluded from Entries unless the user chooses to log it in the next Entry.
- **Gap**: work-hours time covered by neither an Entry nor Away. In practice it's the time before a Bonk is answered; the next Entry covers it by default.

### The day

- A day is the local calendar date, midnight to midnight. Entries made outside work hours (e.g. 21:00) go into that date's file. No Bonks fire outside work hours.
- **Last Bonk**: at the end of work hours, a Bonk asks what the user was on. Answering it records the Entry and marks it as the end of the day. The user can also close the day early from the menu or the capture panel.
- After the day is closed, the **Review** is offered: a notification that opens it when clicked. It never opens on its own.

### Projects

- Hand-maintained list in `projects.md`.
- **Admin** always exists and cannot be archived. It is for non-project work: support, email, and ideas that span several Projects.
- A Project may be linked to one or more git repository paths.
- Projects are never deleted or renamed in place. A Project can be archived (**Archived Project**: hidden from the picker, kept in history). To rename, the old name becomes an **Alias** of the new one, so old day files still resolve.
- Project suggestions: if Bonk sees commits by the user today in a git repo under the scan root (default `~/code`) that isn't linked to any Project, it offers "Add <repo> as a Project, or link it to an existing one?" in the next Bonk panel. Repos linked to any Project (archived ones included) aren't suggested. Dismissed suggestions are remembered in `dismissed-repos.md` and never suggested again.

### Thoughts

- A Thought is a one-line note with an optional Project and a capture date.
- New Thoughts go into the **Inbox** as Kept.
- Triage outcomes: **Kept** (stays in the Inbox), **Done**, **Dropped**. Done and Dropped record the date.

## Hints

- Source (v1): `git log` of each linked repo, filtered to the user's git author email, for the period an Entry covers or for the whole day.
- The user's author email is `git config user.email` read in each repo, so a repo's own setting wins over the global `~/.gitconfig`. A repo with no email gives no Hints.
- Commits on any branch count (merges don't), by commit date.
- Shown beside the capture panel during a Bonk ("3 commits to ClientGiant API"), and in the Review.
- A Hint is never turned into an Entry automatically.
- Second step after v1: pull requests opened, merged or reviewed, via `gh`.

## Review

Offered after the day is closed; also available from the menu for any day.

- The **Log** grouped by Project, with rough time per Project, plus Away and Gap totals.
- That day's Hints.
- Triage of the Thoughts captured that day: Kept / Done / Dropped.
- "Edit day" opens the day file in the user's default markdown editor.

## Resume

Shown in the first Bonk of the day, and after more than 2 hours Away.

- The last Entry.
- The last Entry for each Project active in the last 5 working days.
- Kept Thoughts for those Projects.
- **Standup**: a "Copy standup" button that puts a markdown summary of the previous working day's Log on the clipboard (Monday uses Friday).

## Storage

See [ADR 0001](adr/0001-plain-markdown-storage.md).

- Data folder chosen by the user, default `iCloud Drive/Bonk/`.
- `YYYY-MM-DD.md`: one per day, the Log.
- `inbox.md`: all Thoughts.
- `projects.md`: the Project list.
- `dismissed-repos.md`: repos whose Project suggestion was dismissed, one `- <repo path>` per line. Like the other files, lines that don't parse are kept untouched and reported (in the Bonk panel's suggestions). It lives beside `projects.md` rather than in app preferences because, like a repo link, a dismissal is a decision about the user's Projects, not a machine setting: it is plain text the user can edit to bring a suggestion back, and it syncs with the rest of the data.
- Settings (work hours, interval, thresholds, hotkey, scan root, data folder) live in app preferences, not in the data folder.

### Day file

```md
- 10:58 [ClientGiant] fixing auth redirect
- 12:02–12:58 away
- 14:10 [Admin] support emails
- 17:30 [Bonk] wired up hotkey (end)
```

- One record per line, in time order. `HH:MM` is 24-hour local time.
- Entry: `- HH:MM [Project] text`. Text may be empty.
- Away: `- HH:MM–HH:MM away`.
- Logged Away: `- HH:MM–HH:MM away (logged)`. When the user logs the Away since the previous Entry as part of the next one, its lines are kept and marked `(logged)` in the same write that adds the Entry. Logged Away counts as that Entry's time: it is left out of the Away total, the Gap and Away subtraction.
- `(end)` suffix marks the Entry that closed the day.

### inbox.md

```md
- [ ] retry logic for webhooks [ClientGiant] (2026-12-01)
- [x] book dentist (done 2026-12-02)
- [-] rewrite in Rust (dropped 2026-12-02)
```

- `[ ]` Kept, `[x]` Done, `[-]` Dropped. Project in brackets is optional.
- Kept lines carry the capture date. Done and Dropped lines carry the date they were triaged.

### projects.md

```md
- Admin
- ClientGiant (repos: ~/code/clientgiant-api, ~/code/clientgiant-web)
- Bonk (repos: ~/code/@matt-cairns/bonk) (aliases: Worklog)
- Old Thing (archived)
```

### Format rules

- Parsing is tolerant: lines that don't match are kept untouched and reported, never dropped.
- Writes append or replace a single line. Before writing, the app re-reads the file, so edits made in an editor or by the CLI aren't lost. The one exception is logging Away: marking its lines `(logged)` and appending the Entry happen together, in one re-read and one atomic write.
- Project names are matched case-insensitively, including Aliases. An unknown Project name in a file is shown as-is and offered for adding.

## CLI (v1)

| Command | Does |
|---|---|
| `bonk "text" [-p Project]` | Adds an Entry now. Project defaults to the last used. |
| `bonk later "text" [-p Project]` | Adds a Thought to the Inbox. |
| `bonk today` | Prints today's Log with rough time per Project. |
| `bonk review [YYYY-MM-DD]` | Prints a day's Review (default today). |
| `bonk inbox` | Lists Kept Thoughts. |
| `bonk resume` | Prints the Resume: the last Entry, each recently active Project's last Entry and its Kept Thoughts. |
| `bonk standup` | Prints the Standup (markdown) for the previous working day. |
| `bonk --version` | Prints Bonk's version. |

The CLI reads the data folder from the app's preferences (domain `com.mattcairns.bonk`, see ADR 0002), or from `BONK_DIR` if set.

## Defaults

| Setting | Default |
|---|---|
| Work hours | Mon–Fri 09:00–17:30 |
| Bonk interval | 60 min |
| Away threshold | 15 min idle or locked |
| Resume threshold | 2 h Away |
| Hotkey | ⌃⌥Space |
| Launch at login | On |
| Git scan root | `~/code` |
| Data folder | `iCloud Drive/Bonk/` |

## Open questions

- Should Entries made outside work hours count toward rough time per Project in the Review? (Assumed yes.)
- When should Bonk write Away periods to the day file if the user never answers the next Bonk? (Assumed: as soon as the Away period ends.)
