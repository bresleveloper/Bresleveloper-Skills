---
name: minimal-ai-transcribe
description: Use when the user mentions a voice note, voice message, recording, audio or video file, or a meeting, call or lecture recording that needs transcribing or turning into action items, even if they only say "voice", "recording", "הקלטה", "הודעה קולית", or give an audio file path (.m4a, .mp3, .wav, .ogg, .opus, .aac, .flac, .mp4, .webm) without saying "transcribe". Also use for Hebrew "תמלל" and "תמלול".
---

# Minimal AI transcribe

Turns a recording into one timestamped transcript, cuts it into subject parts of at most 3 minutes, then has one big model read all the parts, one by one in a single context, and extract what the user asked for. Default: action items (what, who, by when).

## Who does what

- **faster-whisper, Hebrew turbo** (on this PC) transcribes the audio locally. The audio never leaves the PC.
- **Cheap model** `nemotron-3-super:cloud`, run through `ollama launch pi`, runs the transcription and reads the transcript to decide where each subject starts. It sees the transcript text, so that text goes to the cloud model. Keep names and other personal details out of its prompts; use paths only.
- **Big model** (Sonnet or Opus, as the user chooses) reads all the parts in order, one at a time, in a single context, and extracts what the user asked for.  If the user did not give one, ask for it.

## Installed here (use these, never search)

- Python with faster-whisper 1.2.1: `$HOME/AppData/Local/Python/pythoncore-3.14-64/python.exe`
- Hebrew turbo model, `ivrit-ai/whisper-large-v3-turbo-ct2` (CTranslate2): `$HOME/.cache/huggingface/hub/models--ivrit-ai--whisper-large-v3-turbo-ct2/snapshots/72ad623a37947395efcc3933132353790e5a12f5`
- GPU: Quadro P2200. CTranslate2 needs the CUDA 12 cuBLAS and cuDNN DLLs, which are not installed, so transcription runs on CPU (int8). `transcribe.py` tries CUDA first and falls back by itself.
- Scripts: `$HOME/.claude/skills/minimal-ai-transcribe/scripts/` (`transcribe.py`, `split_parts.py`, `merge_report.py`)
- In prompts to pi, write paths as `$HOME/...`. Git Bash expands it to the home folder when the command runs, so the prompt text does not contain the user's name. It does not hide the name from pi: the run folder's path and command output still show it, and the transcript text goes to the cloud model. For a recording outside the home folder, use its full path with forward slashes.

## Steps

### 1. Intake

1. **Recording path.** If the user did not give one, use working folder to create "Run folder"
2. **Purpose.** If the user said what the recording is about (meeting, lecture, call, idea...), use their words. Otherwise use action items.
3. **Big model.** If the user did not say Sonnet or Opus, ask with AskUserQuestion before step 5. Recommend Sonnet; Opus is stronger and costs more.
4. **Output language.** according to user preference in session. recordings are in hebrew.

### 2. Run folder

Create `<recording folder>\<recording file name without extension>.transcribe\`, with `parts\` and `extract\` inside it. Every file from this run goes there.

### 3. Transcribe (cheap model)

Write `transcribe-task.md` into the run folder from the template below. Use the Write tool, not Bash. Then run this with Bash and `run_in_background: true`. A long recording takes minutes, and you are notified when the process exits:

```
cd "<run folder in Git Bash form, for example /c/Users/<name>/Music/<recording>.transcribe>" && PI_TELEMETRY=0 ollama launch pi --model nemotron-3-super:cloud -- -p -nc -ne --tools read,write,edit,bash,grep,find,ls --session-dir ./session-transcribe "@transcribe-task.md" < /dev/null > pi-transcribe.log 2>&1
```

When it exits, check that `full-transcript.txt` exists and that `transcribe.log` ends with `DONE segments=N`. If it ends with `ERROR`, show the user that line. If `segments=0`, there is no speech: tell the user and stop.

### 4. Split (cheap model)

Write `split-task.md` into the run folder from the template below. Run the same pi command as step 3, with `--session-dir ./session-split` and `"@split-task.md"`, in the foreground. Its output goes to `pi-split.log`. Check the files, not the reply: `plan.json` and `index.md` must exist, and `parts\` must hold one `part-NN.txt` per entry in `plan.json`. `split_parts.py` prints `OK parts=N` when it writes them. If a file is missing, read `pi-split.log`.

### 5. Extract (one big model, all parts, one context)

Start exactly one Agent: `subagent_type: "general-purpose"`, `model` set to the chosen big model (`"sonnet"` or `"opus"`), and the prompt below. Do not start one agent per part. That one agent reads every part in order, one at a time, and keeps them all in its context, so it can connect what is said in different parts.

Fill in the project context first. Use the CLAUDE.md of the working folder, the folder this session runs in, and paste its full text. If that folder has no CLAUDE.md, write a short summary of the folder instead: what the project is and its main files. Always give the agent the working folder's absolute path, so it can read project files when a part needs them.

The agent runs in the background. Wait for its completion notification, then check that an `extract\part-NN.md` exists for every part listed in `index.md`.

### 6. Report

```
"$HOME/AppData/Local/Python/pythoncore-3.14-64/python.exe" "$HOME/.claude/skills/minimal-ai-transcribe/scripts/merge_report.py" "<run folder>"
```

This writes `report.md`. Tell the user the action items briefly, with their times, the number of parts, and the path to `report.md`.

## Templates

### transcribe-task.md

```
# Task: transcribe one recording

You are a runner. The current folder is the run folder. Do the steps below and nothing else.

Audio file: <audio path, with $HOME for C:\Users\<name>>
Output file: full-transcript.txt

1. Start the transcription in the background. It can take minutes, so do not run it in the foreground:
   nohup $HOME/AppData/Local/Python/pythoncore-3.14-64/python.exe $HOME/.claude/skills/minimal-ai-transcribe/scripts/transcribe.py "<audio file>" full-transcript.txt > transcribe.log 2>&1 &
2. Check progress with: sleep 45; tail -n 2 transcribe.log
   Repeat step 2 until the last line starts with DONE or ERROR. Do not stop before that.
3. If the last line starts with ERROR, reply with that line and stop.
4. If the last line starts with DONE, check that full-transcript.txt exists and that it has lines starting with "[". Reply with the DONE line only.

Rules: do not open, edit or summarise full-transcript.txt. Do not search the disk for Python, whisper or models. Do not install anything. Keep every command short.
```

### split-task.md

```
# Task: split a transcript into subject parts

The current folder is the run folder. full-transcript.txt has one line per speech segment, like:
[00:00:32.100 --> 00:00:33.900] text
The lines are in time order. The first 3 lines are a header; skip them.

1. Read the whole file. If it is long, read it in chunks.
2. Decide the subjects, in order. Start a new part each time the speaker moves to a new topic. Name each part with a short subject in the transcript's language.
3. Each part must be at most 180 seconds long, measured from the start of its first line to the end of its last line. If one subject is longer, split it at a natural pause and name the pieces "<subject> (1/2)", "<subject> (2/2)", and so on.
4. Write plan.json in this folder: a JSON list, in order, one object per part, for example:
   [{"start": "00:00:00.360", "subject": "first subject"}, {"start": "00:00:32.100", "subject": "second subject"}]
   The first "start" is the start time of the first line. Copy every start time exactly from the file. Do not round or calculate them.
5. Run: $HOME/AppData/Local/Python/pythoncore-3.14-64/python.exe $HOME/.claude/skills/minimal-ai-transcribe/scripts/split_parts.py . plan.json
   - If it prints OK, you are done. Reply with the table from index.md.
   - If it prints TOO LONG, add a start point inside each part it names, fix plan.json, and run step 5 again.

Do not edit full-transcript.txt or anything in parts/ by hand. Do not change the text. Do not run anything else.
```

### Big-model prompt (Agent tool, one agent for the whole recording)

```
You extract from one recording. You read all of it yourself, in this one context, so you keep the full picture. The recording is Hebrew speech with timestamps, split into parts.

Project context: the CLAUDE.md of the working folder <absolute path to working folder>, pasted in full (or a short summary of the folder if it has none):
<CLAUDE.md text or summary>

What the user said the recording is about: <purpose>
Task: <task>
Output language: <output language>. Keep Hebrew names and short quotes as spoken.

Parts, in order. Read them one at a time:
<absolute path to parts\part-01.txt>
<absolute path to parts\part-02.txt>
(and so on, one line per part)

How to work:
1. Read part-01, then part-02, and so on. After you read a part, write its answer before you read the next one.
2. Write each part's answer as markdown to <absolute path to the run folder>\extract\part-NN.md. For each item give its timestamp, its owner (as named in the recording, or "unassigned"), its due date or time as said (or "no date"), and a short Hebrew quote where it helps. If nothing in the part matches, write exactly: Nothing in this part.
3. When a part mentions something from the project (a feature, a screen, a name, a term, a file) and you need the project to understand it, search the working folder and read the relevant files. Do not read everything up front. Say in the answer what the project files told you.
4. If a later part continues, changes or contradicts an item from an earlier part, say so in the later part's answer and name the earlier part.

Rules: use only what the recording and the project files say. Never invent owners, dates or items. Do not edit parts\, full-transcript.txt or index.md.
When every part is written, reply with the list of files you wrote and the number of items you found.
```

Task for action items: "List every action item: what must be done, who owns it (as named in the recording, or 'unassigned'), and the due date or time as said (or 'no date'). Add a decision only if it creates an action."
For any other purpose: "Extract what the user asked for: <purpose>."

## Gotchas

- The big-model agent runs in the background. Wait for its completion notification before you check its files.
- If the agent stops before the last part, do not start one agent per part. Restart the same single agent with the same brief and the full part list, so it reads the parts again for context.
- Subagents do not see this conversation. Give them absolute paths and the whole brief.
- On Windows, a timeout or TaskStop kills only the wrapper. pi's node.exe keeps running. To stop a run, find the pi processes with `Get-CimInstance Win32_Process` (CommandLine matching `pi-coding-agent|ollama launch pi`) and stop them with `Stop-Process -Force`.
- `split_parts.py` writes nothing when a part is over 180 seconds. It names the part, and the cheap model adds a start point and runs again.
- The scripts write UTF-8 with LF line endings and accept a BOM on input (PowerShell adds one).
- Keep Bash commands short. Write long files with the Write tool.
- Running a step again overwrites its outputs (`full-transcript.txt`, `parts\`, `index.md`, `extract\`, `report.md`).
