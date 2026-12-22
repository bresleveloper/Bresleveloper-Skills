---
name: shorts-pipeline
description: "Runs this project's whole shorts process: a long Hebrew video in the project root becomes vertical shorts (style B by default), from intake through nine gated stages to delivery. Use it when a long video in the project root should become shorts: requests such as 'shorts from VIDEO', 'go b' or 'go purple' with a video, or 'fix short NN' (inside the process a plain 'go' or 'go b' means style B). It runs the process in place of the older interactive shorts skill, which stays where it is and still supplies the tools."
---

# Shorts pipeline: a long video into vertical shorts

## 1. Scope and authority
- **What it is:** the runbook a fresh session follows to turn a long Hebrew video in the project root into short, fun, engaging vertical shorts (1080 x 1920): the intake, the stages and their gates, the roles, the style and the bar for picks, the rules for every short, the environment and the paths. It is local to this project, not a global skill.
- **`CLAUDE.md` in the project root is the authority.** Where this skill and `CLAUDE.md` ever differ, `CLAUDE.md` wins. Where a playbook or another skill's file differs from `CLAUDE.md`, `CLAUDE.md` wins too.
- **The playbooks** hold the tool commands and the subagent briefs: `.shorts-skill/work/go/README.md`, `.shorts-skill/work/go/briefs/`, and the style files `.claude/skills/shorts/styles/b.md` and `.claude/skills/shorts/styles/purple.md`.
- **The older `shorts` skill** (`.claude/skills/shorts/SKILL.md`) stays where it is and supplies the tools. Its 10-step interactive flow, its candidate scoring and approval steps, and `.claude/skills/shorts/references/scoring-rubric.md` are not used: the stages and the bar here replace them. (CLAUDE.md's table says "stages 3-4"; that is old numbering.)
- **Words:** the owner is the person the shorts are made for; the speaker is the person speaking on camera in the long video, normally the owner.
- **The main session is the orchestrator** (Haiku 5.5): it runs the stages, runs the scripts, checks the files each stage leaves on disk, routes the judgment work, and reports to the owner.

## 2. Intake (stage 0, orchestrator)
1. **Find the video.** The long video is in the project root. One video: use it. Several: ask which. None: ask the owner what they want.
2. **Already processed?** If it is named in `tasks/lessons.md` or `tasks/todo.md`, ask the owner first: new shorts or a fix round? A fix round touches only the named shorts. A cut-only fix is an ffmpeg cut of the delivered MP4, frame-exact at a quiet point, exported as TV range (`scale=out_range=tv`, `-color_range tv`, a decoded frame checked; [00bdcc51]), not the full-range `-pix_fmt yuvj420p -color_range pc` of [bba0dca8], which the owner's editor washes out. Save it as `_v2`, one fix at a time ([bba0dca8]). `.claude/skills/shorts/scripts/export.sh` writes no range flag, so it has no explicit TV step yet. Any other fix reruns from the stage it touches, and each delivery is a new version (stage 9).
3. **Read, in this order:** the lessons digest `.claude/skills/shorts-pipeline/references/digest.md`; then `tasks/lessons.md` itself, newest first, as `CLAUDE.md` says (the digest is an index); then the bar (section 6).
4. **Start the run:** `source .claude/skills/shorts/scripts/env.sh`, then `"$PY" .shorts-skill/work/go/newrun.py TAG "VIDEO.mp4"` (TAG: one lowercase word). It makes the run folder `.shorts-skill/work/TAG/` with the playbook's tools and briefs copied in, and frames/, icons/ and gates/ inside it.
5. **Make the checklist** `tasks/TAG/checklist.md`: one item per stage and per short, each ticked as its gate files appear.
6. **Keep the root clean.** The run's own files stay in `.shorts-skill/work/TAG/`. Scratch, test outputs and copies go to `tasks/`, never the root. Before you move any folder, check that no running process uses it and that nothing in it was written in the last hour. If either is true, wait or ask.

Gate: the run folder and the checklist exist.

## 3. The stages
Each stage ends with a **gate**: files on disk that the orchestrator checks before the next stage starts. A gate that fails is fixed once by the same role. If it fails again with a new fault each time, stop tweaking: escalate to Opus with the evidence, and if Opus cannot settle it, ask the owner (lesson 2026-12-22).

The order:
0. Intake (orchestrator; section 2).
1. Transcribe (script).
2. Pick (Opus, a fresh subagent).
3. Judge the picks (a second fresh Opus agent), three rounds at most.
4. Cut, captions and the face layer (scripts, one set per short).
5. Plan each short's visuals (Opus, one per short).
6. Build the visuals (Sonnet, one per short).
7. Assemble: render, export and validate (Haiku, one per short).
8. Judge each preview sheet (a fresh Haiku per short).
9. Deliver, report and add lessons (orchestrator).

Nothing is capped: renders and stages run in parallel (the owner, 2026-12-22: go all in, the runs are night jobs, the machine may choke).

### Stage 1. Transcribe (script)
- `"$PY" .shorts-skill/work/locked.py "$PY" .claude/skills/shorts/scripts/transcribe.py VIDEO --output .shorts-skill/work/TAG/transcript.json`. The script is a bundled step of this pipeline, not a separate skill: faster-whisper with the ivrit.ai turbo model (`ivrit-ai/whisper-large-v3-turbo-ct2`, in `.shorts-skill/models`), Hebrew, with word times. `--device auto` picks the device.
- Over 20 minutes: windows of 20 minutes, a new one every 15 minutes (0-20, 15-35, 30-50, ...). Cut each window to WAV (`ffmpeg -ss START -t 1200 -vn -ac 1 -ar 16000`), transcribe it, add START to every time. Keep each segment from the window whose own 15-minute block holds its start; the last window keeps everything to the end; rebuild the captions from the kept words. Script it; never hand-edit the timeline.
- Write `.shorts-skill/work/TAG/transcript.txt`: one line per segment, `mm:ss text`. Opus reads this file; word times come from `"$PY" .shorts-skill/work/TAG/show.py A B`.
- There is no face map stage: the speaker's face is found inside the picked ranges, in stage 4 (the owner, 2026-12-22).
- The global `transcribe` skill is for action items from recordings. The shorts path is this stage, because its word times feed the cuts.
- Gate: times rise, the first starts near 0, the last ends at the video's end.

### Stage 2. Pick (Opus, a fresh subagent)
- Its brief: `tasks/lessons.md`, `.shorts-skill/work/TAG/transcript.txt`, the bar (section 6) and style B (section 5).
- If someone else speaks in the video, first make a speaker timeline from the audio (`tasks/lessons.md`, "A talk with a friend").
- Picks are **word-level**: each range starts on a word's start time and ends on a word's end time (from show.py). Stage 4 checks that the speaker is on camera in every range. A range where the speaker is off camera comes back here with the reason and is reworked, never held.
- Output: `tasks/TAG/plan.md` (per pick: the Hebrew title, the hook line, the ranges in order with their times, the payoff, the length, and why it passes the bar) and `.shorts-skill/work/TAG/picks.json` (per pick: `short`, `title`, `ranges` as `[start, end]` seconds).
- Gate: every pick has a hook, a payoff, word-level ranges, and a length of 30 s to 2.5 min (or a stated reason).

### Stage 3. Judge the picks (Opus, a second fresh subagent)
- It reads `tasks/TAG/plan.md`, `.shorts-skill/work/TAG/transcript.txt` and the bar, and writes `tasks/TAG/judge.md`: PASS, or the rule the pick fails. That file is the gate.
- A failing pick goes back to the picker with the notes. **Improve means a real change:** another stretch, a new hook, a new order, a new ending. Rewording the notes is not an improvement.
- Three rounds at most; then drop what still fails and tell the owner.

### Stage 4. Cut, captions, face (scripts, one set per short)
- **Cut** the clean base from picks.json with the playbook's cut brief (`.shorts-skill/work/go/briefs/CUT.md`, `.shorts-skill/work/go/tools/build.py`) and its checks (`.shorts-skill/work/go/tools/cutverify.py`, `.shorts-skill/work/go/tools/cutcheck.py`, `.shorts-skill/work/go/tools/joincheck.py`). The clean base lives in the run folder and is deleted once its anim passes.
- **Captions:** Clean only, 20% larger (67 px). Brief `.shorts-skill/work/go/briefs/CAPTION.md`; component `.claude/skills/shorts/remotion/src/components/CleanCaptions.tsx`; reference `.claude/skills/shorts/references/caption-styles.md`. Check the first caption at every join with show.py.
- **Face:** `"$PY" .claude/skills/shorts-face/scripts/face_cut.py cut VIDEO .shorts-skill/work/TAG/b/face_NN/face.mp4 --ranges "S1-E1,S2-E2" --size 1080x960 --fps 30 --report .shorts-skill/work/TAG/b/face_NN/face_report.json --sheet .shorts-skill/work/TAG/b/face_NN/face_sheet.jpg`. It finds the speaker's face inside the picked ranges only: it samples one frame a second inside each range and nothing else, so its time follows the length of the short, not of the source (2026-12-22). The face rules live in `.claude/skills/shorts-face/SKILL.md`; read them there.
- The face cut's last stdout line is `FACE PASS`, `FACE WARN: <reason>` or `FACE FAIL: <reason>`:
  - FAIL writes no MP4: send the pick back to stage 2 with the reason.
  - WARN: read each reason; continue only if `.claude/skills/shorts-face/SKILL.md` lists it under accepted WARN limits and the sheet agrees.
  - `webcam size differs` is never accepted: the pick goes back to stage 2, which takes its ranges from one webcam size.
  - `AMBIGUOUS` (two faces in the ranges, no `--hint`): Opus opens frames of those ranges and gives the speaker's box; rerun once with `--hint X,Y,W,H`; if that is not clear, ask the owner.
- Then check every join of the face layer frame by frame (`tasks/lessons.md`, "Check every join").
- Gate: the face MP4 has the same frame count as the clean cut, and its sound matches the clean cut (the checks in section 4 of `.claude/skills/shorts/styles/b.md`).

### Stage 5. Visual plan (Opus, one fresh subagent per short)
- Plan in style B (sections 1 and 2 of `.claude/skills/shorts/styles/b.md`): one scene per idea, about 2 sentences or 7-8 s, never under ~4 s; a hard cut at the idea's first word; each element pops on its word; each scene ends on a state change. Obey the pace rules (section 7).
- Output: `tasks/TAG/plan_NN.md`: each scene with its start and end on the short's clock, the word that triggers each element, the kit pieces it uses (`.claude/skills/shorts/remotion/src/slides/kit.tsx`), and the end card. Audit it against section 2 of `.claude/skills/shorts/styles/b.md` before writing.
- If a slide needs what the screen showed, take the frames at those times (a script), and check them.
- Gate: every scene lies inside the short; the pace rules hold; no woman and no private data appear.

### Stage 6. Build the visuals (Sonnet, one per short)
- Its brief: its `tasks/TAG/plan_NN.md`, section 3 of `.claude/skills/shorts/styles/b.md` (how to build), `.claude/skills/shorts/remotion/src/FaceSlides.tsx`, `.claude/skills/shorts/remotion/src/slides/kit.tsx`, and `.shorts-skill/work/go/briefs/SHP.md` for new shapes. Not `.shorts-skill/work/go/briefs/LAYER.md`: it describes the purple band (1080 x 1306); B's slides fill rows 0-959.
- It writes its deck files under `.claude/skills/shorts/remotion/src/TAG/`, runs `tsc` in `.claude/skills/shorts/remotion/`, and renders stills with `.claude/skills/shorts/remotion/render_faceslides_assist.mjs` and `--stills`. The stills use the short's real captions.json (from the cut) and carry `--durationInSeconds` (the short's total). A still with the wrong captions or duration is a pipeline bug, not a deck bug (lesson 2026-12-22).
- Gate: each part file is over 2 KB and holds no `() => null` stub (a stub is two lines); `tsc` is clean; the stills show the content.

### Stage 7. Assemble (Haiku, one per short, renders in parallel)
- Final render with `.claude/skills/shorts/remotion/render_faceslides_assist.mjs`: `--entry`, `--face` (the face MP4), `--captions` (the real captions.json), `--deck`, `--end-card-at`, `--durationInSeconds`, and an explicit `--out`. Run it under `"$PY" .shorts-skill/work/locked.py`.
- Export: `bash .claude/skills/shorts/scripts/export.sh --input-dir DIR --output-dir DIR --platform youtube`. Validate: `bash .claude/skills/shorts/scripts/validate.sh --output-dir DIR`.
- Checks: `.shorts-skill/work/go/tools/rendercheck.py`, `.shorts-skill/work/go/tools/flashcheck.py`. A preview sheet: `.shorts-skill/work/go/tools/sheet.py` or `.shorts-skill/work/go/tools/shortsheet.py`.
- Gate: the MP4 exists and validates; its duration equals the sum of its ranges (plus the end card's pad, when the short has one); its last frame is the brand end card.

### Stage 8. Judge the sheets (Haiku, one fresh agent per short)
- Why a judge at all: the gates already check the file's numbers (frame count, sound, duration). Only a look at the picture catches a cut-off caption, a second face or small text.
- The judge opens the preview sheet itself and answers a yes/no checklist: the speaker's cut-out is the only face and sits at the bottom; the captions are Clean, complete and not cut at any edge; the slide text reads on a phone; the scenes change at the times in `tasks/TAG/plan_NN.md`; the end card comes last (section 4 of `.claude/skills/shorts/styles/b.md`).
- Check the first real runs against the owner's eye. If Haiku misses what the owner sees, move this role to Sonnet.
- Fixes go by SendMessage to the agent that owns the file: the builder for visuals, the assembler for render settings. Then the final render.

### Stage 9. Deliver (orchestrator)
- Only the anim goes to `shorts/`: `shorts/short_NN_b.mp4`. Never overwrite: a fix is `shorts/short_NN_b_v2.mp4`, then `_v3`, next to the version before it.
- Accepted shorts are the owner's. The owner moves the calm ones to shorts/normals/dones/, adds a Hebrew title to the file name of the B ones (and of some other sets), and deletes the rejects (the owner's deletes go to the Recycle Bin; an agent's `rm` skips it). Never write into that dones/ folder, never rename the owner's titled files, and never delete a file of the owner's.
- Report to the owner: the titles, and anything still open. Write the review in `tasks/todo.md` and add lessons to `tasks/lessons.md`.

## 4. Roles, and scripts versus models
Every step is one of five kinds. The kind picks the tool:
- **Script** (no model): transcription, the face cut-out (for the picked ranges), cuts, captions, renders, export, validation, sheets. A script writes a file; the orchestrator checks that file.
- **Judgment** (Opus): picks the word-level segments, judges the picks, plans each short's visuals. Exception: the sheet check (stage 8) is a yes/no list, done by Haiku.
- **Build** (Sonnet only): the visual code of each short, from its plan.
- **Assembly** (Haiku): the final renders, export and delivery, all shorts at once.
- **Chores** (Nemotron through pi): copies, moves, deletes, file checks. Never picks, plans, visuals or final renders.

| Role | Model and call | Does | Never does |
|---|---|---|---|
| Orchestrator | the main session, Haiku 5.5 | runs the stages in order, runs the scripts, checks each gate file, routes, reports | picks, plans, judges pictures, writes visual code |
| Judge and planner | Opus: Agent tool, `model: "opus"`, a fresh subagent per task | word-level picks, the judge of the picks, the visual plan of each short | writes code, renders |
| Builder | Sonnet: Agent tool, `model: "sonnet"`, one per short, all at once | the Remotion parts and stills of its short, from its plan | picks, judges, final renders |
| Assembler | Haiku: Agent tool, `model: "haiku"`, one per short | final renders (through `.shorts-skill/work/locked.py`, which runs them at once), export, validation, delivery | visual code, judgments |
| Sheet judge | Haiku: Agent tool, `model: "haiku"`, one per short, a fresh agent (not the one that rendered the short) | yes/no checklist on each preview sheet (stage 8) | picks, plans, visual code, renders |
| Chores | Nemotron: `ollama launch pi` (`.shorts-skill/work/duo/MINION.md`) | copies, moves, deletes, file checks | everything above |
| Face | a script: the `shorts-face` skill (`.claude/skills/shorts-face/`) | the face cut-out for the picked ranges, the speaker's face found inside them | judgment of any kind |

- Nemotron takes one line per call. A real job goes in a file in the run folder, and the one line says `Read <file> and do exactly what it says`. Verify the files it writes. Its config traps (pi rewrites the models.json in its own config folder under the home folder; HTTP 429 is the account's session quota) are in the memory note minion-pi-nemotron.
- If a usage limit stops an agent, resume it by SendMessage with what is on disk. Never relaunch it.
- **Not in the table?** Ask the owner which role, log the answer in `tasks/lessons.md`, and add a row to the roles table in `CLAUDE.md` (and to this one).

## 5. Style: B, always
- **Style B is the default for every short, always.** A plain "go" or "go b" means B (`.claude/skills/shorts/styles/b.md`).
- **Purple only when the owner says "go purple"** (`.claude/skills/shorts/styles/purple.md`).
- B: the slides fill rows 0-959 of the 1080 x 1920 frame. The speaker's cut-out sits on black in rows 960-1919, centred, fixed (no tracking, no zoom), with the head top under the captions' last line. Captions sit above the head at the seam. No hook pill, no static line, no logo except the end card: the end card that `.claude/skills/shorts/remotion/src/FaceSlides.tsx` draws at `--end-card-at` (its image is in `.claude/skills/shorts/remotion/public/brand/`), last on screen, after the payoff (section 1 and rule 8 of `.claude/skills/shorts/styles/b.md`).
- If the speaker's face is on camera anywhere in the video, every B short shows that face at the bottom, whatever the moment's picture shows. The no-face layout (section 7 of `.claude/skills/shorts/styles/b.md`) is only for a video where the speaker never shows their face, when the owner asks for the screen only, or when the owner says the picture is bad (then "fully animated": the whole sound, in order, no cuts, no face).
- Compilations (agents talking live, model comparisons) are made alongside the regular shorts, never instead. Each has a line saying what it is, a strong opener, and an order that builds, with the best last.
- A new visual base is made only when the owner asks: four concepts as still boards, and the owner picks one before any animation starts.

## 6. The bar for picks
- **Hook first, money last:** the best hook opens the short, even if it comes from later in the video. The money or payoff closes it, kept whole. A hook the owner liked: "אתה רוצה להגיע לירח? עובדים על זה אקטיבית לכבודך".
- **Every short has** (a) a real hook, a question or a statement that grabs, and (b) a full talking point from start to end, so the viewer understands it and gets it fulfilled.
- **Every short passes one of three:** an AI reveal or a tip the viewer can use now; money with numbers; or real emotion (a rant, snide talk, a real laugh). Prefer real-life proof. Skip how a technology works, web-101 lectures, advice with no proof, pep talks, and money with no numbers.
- **Length:** 30 s to 2.5 min, generally. A recommendation (the owner, 2026-12-03): a short may run shorter or longer when its moment needs it, and the plan says why.
- **One talking point per short.** Moments may reorder. Two shorts may share a sub-part when both are viable on their own (the owner, 2026-12-03). Do not gather a topic from all over the video (compilations are the exception).
- **Style B:** skip or flag a pick where someone else talks most of the time, since B shows the speaker the whole time. Flag private data and any woman on screen.
- **No quota, no minimum.** A weak video gets fewer shorts. Quality over count.

## 7. Rules for every short
- **Captions:** always Clean, 20% larger than the skill's default (67 px). Never mix caption styles.
- **Visibility first:** anything on screen (icons, labels, arrows, lines, text) is big and clearly visible on a phone: full opacity, strong colours, thick strokes. Nothing small, faint, thin, cramped or cut off at an edge. If it doesn't fit, remove something or shrink the background, never the message. Real things look like themselves (personal folders are classic yellow folders); blocking is fat red.
- **Simpler and cleaner:** the fewest elements that carry the message. Motion lands on the spoken words. Cut anything that doesn't carry the message.
- **Animation pace: calm, never faster than the reference** (the owner, 2026-12-14: "make the animations not to go too fast, the current rate of anim is good"). The reference is the owner's v3 shorts, short_01_b_v3 and short_02_b_v3:
  - a scene every 5-8 s, never under ~4 s;
  - about one new beat every 1.5 s on average, and at least ~0.6 s between two separate beats (a group that pops together may stagger 0.05-0.12 s per item);
  - each element pops once, on its word, with the kit's `Pop` (visible in 0.1 s, settled in ~0.3 s), then stays still;
  - nothing flashes, shakes, spins fast or loops in a hurry; a glow breathes on a 2.4 s cycle; a calm hold of 2-4 s is fine;
  - if a plan asks for more beats, drop the weakest beats. Don't speed the motion up.
- **No holds:** a scene changes by a hard cut. Never hold a frame to cover a gap: in B a hold froze the speaker (`tasks/lessons.md`, "Holds froze the face").
- **Named products** show their real icon, and only when the words name them.
- **Show no women or girls on screen**, ever: never draw or show a woman or a girl. If the speaker is a woman, show her point of view or use objects.
- **Camera (purple only):** slide left to right and back only when relevant content sits on both sides. If everything is on one side, hold the frame there. Once it slides, keep sliding to the end and follow the focus. With no clear focus: start on the left, move a bit faster to the right, then slowly back left.
- **Export:** one version per short, at the best quality. Don't ask the owner about platforms.

## 8. Environment
- Every Bash call starts with `source .claude/skills/shorts/scripts/env.sh` (it sets `$PY` and `$SHORTS_ROOT`). Shell state does not carry between calls.
- Call Python as `"$PY"`. Never `python`, and never a bare `bash` for `.shorts-skill/work/locked.py` (on Windows a bare `bash` can be WSL's bash): use `"$PY" .shorts-skill/work/locked.py "$PY" ...` or the script's own lock.
- Renders and clean builds run in parallel (the owner, 2026-12-22: go all in, no caps on parallel subagents or scripts; the runs are night jobs and the machine may choke). `.shorts-skill/work/locked.py` runs each command at once. `SHORTS_RENDER_LOCK=1` makes it queue renders one at a time again (the old rule: two Remotion renders at once ran the machine out of memory; tasks/face ex/findings.md, lines 153-154). A Whisper job on the 5 GB GPU can die beside a render: rerun it alone.
- Never `sed -i` on a CRLF file (`CLAUDE.md` and `tasks/*.md` are CRLF): use the Edit tool or Python on bytes.

## 9. Paths and files
All paths are from the project root, the folder that holds `CLAUDE.md`. `CLAUDE.md` and the briefs also use short names: styles/, references/, remotion/ and scripts/ sit under `.claude/skills/shorts/`; go/ sits under `.shorts-skill/work/`.

| What | Where |
|---|---|
| Project root | only `tasks/`, `.shorts-skill/`, `.claude/`, `shorts/`, `docs/`, the owner's long videos, `CLAUDE.md` (Claude Code reads it from here) and `.ignore` (the search tool reads it from here). Everything else, scratch and test outputs included, goes to `tasks/` |
| Long videos in | the project root |
| Finished shorts | `shorts/` |
| Run folder and its work | `.shorts-skill/work/TAG/` (made by `.shorts-skill/work/go/newrun.py`). The older runs in `work/` at the project root are references only; `work/faceskill/` holds the face skill's test outputs |
| Plans, checklist, judgments | `tasks/TAG/` |
| Lessons: read before every run; add a lesson after every correction | `tasks/lessons.md`, and its digest `.claude/skills/shorts-pipeline/references/digest.md` |
| Plans for new work (checkable items) and reviews | `tasks/todo.md` |
| The shorts skill: the shorts tools (its interactive flow is replaced by the stages here) | `.claude/skills/shorts/`, `.claude/skills/shorts/SKILL.md` |
| Its scripts | `.claude/skills/shorts/scripts/`: `.claude/skills/shorts/scripts/transcribe.py`, `.claude/skills/shorts/scripts/preflight.sh`, `.claude/skills/shorts/scripts/detect_gpu.sh`, `.claude/skills/shorts/scripts/export.sh`, `.claude/skills/shorts/scripts/validate.sh` |
| The style rules, how to build, the checks | `.claude/skills/shorts/styles/b.md`, `.claude/skills/shorts/styles/purple.md` |
| Captions: Clean only | `.claude/skills/shorts/references/caption-styles.md` |
| Remotion | `.claude/skills/shorts/remotion/`: `.claude/skills/shorts/remotion/src/FaceSlides.tsx`, `.claude/skills/shorts/remotion/src/slides/kit.tsx`, `.claude/skills/shorts/remotion/src/components/CleanCaptions.tsx`, `.claude/skills/shorts/remotion/render_faceslides_assist.mjs` |
| Remotion patterns; export specs | `.claude/skills/shorts/references/remotion-patterns.md`; `.claude/skills/shorts/references/platform-specs.md` |
| The face skill: the face cut-out for the picked ranges, the speaker's face found inside them (script, no model) | `.claude/skills/shorts-face/` |
| The playbook's tools: build.py, show.py, the cut and render checks, the sheets, gpulocked.py | `.shorts-skill/work/go/tools/` (for example `.shorts-skill/work/go/tools/gpulocked.py`) |
| The subagent briefs. FACE.md is the old 440 x 440 card for purple, not B | `.shorts-skill/work/go/briefs/`: `.shorts-skill/work/go/briefs/CUT.md`, `.shorts-skill/work/go/briefs/CAPTION.md`, `.shorts-skill/work/go/briefs/LAYER.md`, `.shorts-skill/work/go/briefs/SHP.md`, `.shorts-skill/work/go/briefs/REND.md`; `.shorts-skill/work/go/briefs/FACE.md` |
| Models, Python, render wrapper (a queue only with `SHORTS_RENDER_LOCK=1`) | `.shorts-skill/models`, `.shorts-skill/venv`, `.shorts-skill/work/locked.py` |
| The global transcribe skill: action items from recordings; not the shorts path | outside the project, in the user's global skills |
| Not used here | `.claude/skills/shorts/references/scoring-rubric.md` (the bar replaces it), and the shorts skill's candidate scoring and approval steps |

## 10. The checks
- `"$PY" .claude/skills/shorts-pipeline/scripts/lessons_check.py` checks that the digest cites every lesson item in `tasks/lessons.md`: it prints DIGEST CURRENT, or the items missing or stale (`--list` prints every item with its id). Run it at intake. When it is stale, read the missing items in `tasks/lessons.md` itself. After stage 9 adds lessons, bring the digest up to date until it prints DIGEST CURRENT.
- `"$PY" .claude/skills/shorts-pipeline/scripts/skill_check.py` checks this file: the frontmatter, at most 250 lines, and that each backquoted project path exists (placeholders and `*` paths are skipped). It prints SKILL CHECK PASS. Run it after any edit to this skill or its references.

## 11. How we work
- **Scripts for fixed work, models for judgment** (section 4). A fixed command goes in a script or a brief, never in a model's choice: the model does not decide whether to run it.
- **Check on disk.** A subagent's report is a claim, not proof. Open its files, frames or sheets before the next stage.
- **Keep the checklist.** Each run has `tasks/TAG/checklist.md`, ticked as gate files appear.
- **Work slow and minimal:** the smallest change that works, one-line edits where possible. Ask when something is unclear.
- **Code:** Python for backend and APIs. Web frontends: HTML5, CSS, modern JavaScript. The shorts' animations are Remotion (React/TSX) in `.claude/skills/shorts/remotion/`.
- **Changing existing code:** match its interfaces, check what else depends on it, put new logic in helper functions.
- **New features or non-trivial refactors:** plan in `tasks/todo.md` as checkable items, audit the plan, check in with the owner, then build. Red/green TDD where a test is possible. If something goes sideways, stop and re-plan.
- **Bug reports:** just fix them. Point at the log or error and resolve it.
- **Proof before done:** no task is done without evidence (an output file, frames, test output). Report what changed and what is still open.
- **Corrections:** after any correction from the owner, add a lesson to `tasks/lessons.md` (what / why / how to apply). Read `tasks/lessons.md` itself before every run, newest first, as `CLAUDE.md` says (the digest is an index).
- **Installs:** runtimes, venvs, models and binaries stay inside the project folder, not global.
