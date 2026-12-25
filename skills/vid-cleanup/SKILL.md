---
name: vid-cleanup
description: Use when a video is finished and its leftovers should go - "vid cleanup", "made a vid, clean up", or a disk filled by Remotion or VideoPad (Temp bundles, VideoPad cache, webpack cache, past videos' images, video and sound).
---

# vid-cleanup

Frees the disk after a video. `vid-cleanup.ps1`, beside this file, holds every rule about what may go. You choose what else to keep, run it, report, and ask one question.

- Real project files (images, video, sound) go to the **Recycle Bin**.
- Temp leftovers and caches are **deleted for good**.
- The Recycle Bin is emptied **only after the user has seen the table and said yes**.

## First time on a machine

Copy `config.example.json` to `config.json` and set the keys below. `config.json` and `keep.txt` both sit beside the script.

| Key | Meaning |
|---|---|
| `projectsRoot` | the folder of video projects |
| `remotionDirs` | Remotion apps whose past clips in `public` and webpack cache may go |
| `safeDir` | where finished videos are copied; nothing in it is deleted, except inside a `remotionDirs` app that sits in it |
| `keepFolders` | tool folders inside `projectsRoot` |

Ask the user for a path you don't know.

## Run

`powershell -NoProfile -ExecutionPolicy Bypass -File "<this folder>\vid-cleanup.ps1" -Action <action>` with a 10 minute timeout.

Whenever the script prints `STOPPED`, tell the user why and wait. Don't close programs or make room for it yourself. If the Recycle Bin is too small, they can raise its size limit (Recycle Bin > Properties) or review and empty it themselves.

1. **Scan** (changes nothing).
2. **Picks.** Each project keeps one character sheet and one storyboard. For each project the scan lists that has none in `keep.txt`, find them by file name and the project's notes, and add them: paths relative to `projectsRoot`, wildcards allowed, `#` comments. Add there too: logos without "logo" in their name, and inputs still in use (reference clip, voice recording, a paused job's frames). No sheet or storyboard, or unsure about an input: say so in the report. A project's privacy notes apply to opening its pictures. After editing, Scan again: it names the lines that match no file.
3. **Clean.**
4. **Report**: the script's table and totals as printed, then your picks, then anything under "Not removed" that needs the user (a finished video with no copy, files in use).
5. **Ask**: "Happy? Can I empty these from the Recycle Bin too?"
6. Yes: **Empty**. It removes only what this script put there; add `-All` only if, after the table, they ask for the whole bin. Something missing: **Restore** (puts back everything this script has in the bin), add it to `keep.txt`, Clean again and ask again.

## Rules

- The yes for Empty comes after the table. "Go", "do everything" or "empty it too" said before the table is not that yes.
- The script is the only thing that deletes. A file it keeps stays: report it. If the user then names it and asks for it gone, send that one file to the Recycle Bin.

| Thought | Reality |
|---|---|
| "They said go, so I can empty the bin as well" | The bin is their safety net until they have read the table. |
| "This leftover is obviously junk" | Say so and let them decide. |
| "The bin is full, I'll empty it to make room" | That destroys files you never showed them. Report the `STOPPED` line. |
