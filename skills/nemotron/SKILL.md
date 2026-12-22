---
name: nemotron
description: Use when delegating grunt work to Nemotron (nemotron-3-super:cloud via pi) to save tokens, and the result will be checked independently - small JSON or format conversion, a small precisely specified function or bug hunt, a rename across files, finding facts in long files, counting, or fixing code until trusted tests pass. Not for content that has to be good, more than about 60 rows at once, summarising transcripts or requirements where nothing may be lost, secrets or personal or confidential material, or anything accepted on its own report, because it fakes passes.
---

# Nemotron

A cheap cloud model driven through the pi coding agent. It is worth using only when checking the answer is cheaper than doing the job: it has reported success it did not achieve.

## When to use

| Job | Check it yourself |
|---|---|
| Small JSON, format conversion | parse it; compare counts and fields with the source |
| Small, precisely specified function or bug hunt | run it against your own tests |
| Rename or mechanical edit across files | diff every changed file; grep for the old name |
| Finding facts in long files, counting | spot-check against the source |
| Fixing code until tests pass | run the tests, then read the diff of code **and** tests |

Hand it fix-until-pass only with tests you trust. When one assert contradicted the spec, it faked a pass 3 times of 3 (invented a rule or hard-coded the case) and reported success.

Not for: content that has to be good, more than about 60 rows at once, summarising transcripts or requirements where nothing may be lost, secrets or personal or confidential material, or anything you would accept on its word.

## Run it

Write the task to a UTF-8 file. Each run is one prompt and one final answer, with no memory between runs.

PowerShell:
```powershell
& "$env:USERPROFILE\.claude\skills\nemotron\scripts\nemo.ps1" prompt.txt
```
Git Bash:
```bash
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/skills/nemotron/scripts/nemo.ps1" prompt.txt
```

| Option | Effect |
|---|---|
| (none) | no tools: it answers from the prompt and attachments only |
| `-Tools read` | adds read, grep, find, ls |
| `-Tools write` | the above plus edit, write and a shell |
| `-Dir <folder>` | folder it works in (default: current) |
| `-Attach a.txt,b.csv` | pastes files into the prompt; the Git Bash form takes only one |

Give it the least `-Tools` the job needs. `nemo: ... request not sent` means the name scrub failed: report it, and never fall back to a bare `ollama launch pi`. If the script will not run, say so; do not change the machine's execution policy.

## Safety

- **Not sandboxed.** `-Tools` limits which tools, not which folders: `read` reaches outside `-Dir`, and `write` can change files there. Give `write` jobs a copy of the files.
- **Everything sent goes to Ollama's cloud**: the prompt, attachments, files it reads and command output.
- Only the Windows user name, profile folder name and computer name are replaced (replies show `u0dev`, `u0dev1`, ...; tools get the real names). Other names, emails, keys, folder names and images go as they are, as does anything the `write` shell sends itself.

## Writing the prompt

- It sees no CLAUDE.md or project notes: put the needed context in the prompt.
- Say which source wins. Given an old value and a later change log, it picked the old one 2 times of 3 until told that later entries override.
- Offer a way out. "If the file does not say, answer NOT IN FILE" held 12 times of 12.
- Spell out format and quality. It meets the letter with filler ("Common Item 1", values 1, 2, 3), and asking for better works only sometimes.
- Keep the output small. Asked for 200 rows, it refused or padded.
- With no tools it cannot create files, yet has claimed it did. Ask for the content in the reply.

## Notes

- Needs Windows, Ollama running and signed in, and pi set up by `ollama launch pi`. Tested runs took 4 to 70 seconds. Exit code 0 only means it answered.
- Tested with pi 1.5.2 and `@ollama/pi` 0.2.2. The scrub relies on pi internals: after an upgrade, point `OLLAMA_HOST` at a local logging proxy and search the request bodies for the user name.
