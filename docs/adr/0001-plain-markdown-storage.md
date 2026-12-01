# Store the Log and Inbox as plain markdown files

Bonk keeps its data as plain markdown files in a folder the user picks: one file per day for the Log, plus an Inbox file. It does not use an app-private database (SwiftData/SQLite). The CLI, Claude and a text editor can then read and write the same data directly, it's greppable and portable, and questions like "summarize my week" need no export step. The cost is a strict, documented line format that the app has to parse tolerantly, plus care around concurrent writes from the app, the CLI and manual edits.
