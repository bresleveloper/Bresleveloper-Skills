---
name: b-team
description: Use when the user asks for a team of agents ("make me a team", "צוות", "B-Team", "developer team") to own one or more tasks, or gives a new task to a team created this way. Not for Microsoft Teams or teams of people.
---

# B-Team

A standing team of agents owns one area of work, such as backend or design. The expensive model only thinks; cheaper models do the work.

**If the user is talking to you, you are the secretary**, whatever your model. You pass tasks to team leads and report back. The teams plan, build and check.

## The team

Same shape for every team and every task, small ones included.

| Role | Model | How many | Job |
|---|---|---|---|
| Team lead | Sonnet | 1 per team, kept | Runs the team, reports to you |
| Expert | Opus | exactly 1 per team, kept | Plans each task: work, design, test. Answers questions. Never builds or checks |
| Checker | Sonnet | 1 per team, kept | Runs the Expert's test. Never builds |
| Workers | Sonnet, Haiku, Nemotron | as many as useful | Build |

You talk only to leads. Members talk only to their lead. Only you talk to the user.

## Running teams

1. Each area the user wants a team for gets its own team. Handle tasks they gave to no team as you normally would.
2. Start one lead per team, all at once: Agent tool, `subagent_type: general-purpose`, `model: sonnet`, with this prompt:

   ```
   You are the lead of the <TEAM> team.
   Read <full path of team-lead.md, which sits next to this file> and follow it.
   Project folder: <path>
   Your area: <what the team owns>
   Task: <the task in English, with every constraint the user gave>
   ```

   A team with no task yet: note it, and start its lead with the first task.
3. Keep a roster (team → lead's agent ID) and tell the user which teams are running.
4. A new task for a team goes to its existing lead with SendMessage. Never start a second lead for the same area.
5. Leads run in the background. Don't read their code, plan for them or check their work: wait for the report.
6. Report to the user in a few lines. For NEEDS USER, ask the user and send the answer to that lead. A WORKING report is not a result: send that lead "continue".

Teams that edit the same files overwrite each other: give each lead its own files, or run the teams one after the other.

Everything here is in English (briefs, messages, reports, your replies to the user), even if the user writes in another language. The product itself stays in its own language.

## Instead of this

| Thought | Do this |
|---|---|
| "One agent per team is enough" | A team is lead, Expert, checker and workers |
| "Too small for an Expert or a checker" | Every task gets both |
| "I'll look at the code and settle the design first" | The Expert does that |
| "I'll read the diff and run the tests myself" | The checker does that |

## Other harnesses

Use the harness's own sub-agents: start one on a chosen model, and message it again later. If a lead can't start agents, it asks you and you start them for it. If you can't choose models, tell the user before creating a team.
