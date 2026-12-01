# Bonk

Personal macOS tool for accounting for a working day across projects and capturing thoughts to deal with later.

## Language

### The day

**Bonk**:
A prompt that asks what you've been working on, shown via the menu-bar icon and a notification (never by stealing focus), fired roughly an hour after your last Entry during work hours.
_Avoid_: Check-in, reminder, nudge

**Entry**:
A timestamped record of what you have been working on, belonging to exactly one Project. It looks back: it accounts for the time since the previous Entry.
_Avoid_: Log item, time entry, activity

**Log**:
The ordered Entries for one day.
_Avoid_: Timeline, journal, timesheet

**Away**:
Time when the Mac was locked or idle for more than about 15 minutes. It's excluded from Entries unless you choose to log it.
_Avoid_: Break, idle time

**Gap**:
Work-hours time covered by neither an Entry nor Away.
_Avoid_: Untracked time, hole

**Snooze**:
Putting off a Bonk for a set time, for example during a meeting.
_Avoid_: Dismiss, skip

**Last Bonk**:
The Bonk at the end of work hours that asks what you were on and closes the day. You can also close the day early yourself.
_Avoid_: End-of-day prompt, clock-out

**Review**:
The end-of-day look at the Log grouped by Project with rough time per Project, the day's Hints, and triage of the day's Thoughts.
_Avoid_: Summary, report, retro

**Resume**:
The "where was I" card in the first Bonk of the day or after a long break: your last Entry, the last Entry for each recently active Project, and their Inbox Thoughts. It also offers the standup copy of the previous working day.
_Avoid_: Recap, catch-up

**Standup**:
A copyable summary of the previous working day's Log, offered in the Resume.
_Avoid_: Daily report

### Work buckets

**Project**:
A named body of work you keep track of by hand. It may be linked to one or more git repositories.
_Avoid_: Client, workspace, repo

**Admin**:
The always-present Project for non-project work: support, email, and ideas that cross several Projects.
_Avoid_: Misc, general, overhead

**Archived Project**:
A Project hidden from the picker but kept in history. Projects are archived, never deleted or renamed in place.
_Avoid_: Deleted project, inactive project

**Alias**:
An old name that still resolves to a Project, so past Logs keep working after a rename.
_Avoid_: Nickname, synonym

### Later

**Thought**:
Something to deal with later that you can't tackle now. It may name a Project.
_Avoid_: Note, idea, task, todo

**Inbox**:
The holding place for Thoughts until they are reviewed.
_Avoid_: Backlog, later list

**Kept** / **Done** / **Dropped**:
The outcomes of triaging a Thought: it stays in the Inbox, you did it, or it's not worth doing.
_Avoid_: Archived, deleted, completed

### Hints

**Hint**:
Git activity (commits, pull requests) shown beside a Bonk or the day's review to jog your memory. A Hint is never an Entry itself.
_Avoid_: Suggestion, auto-entry
