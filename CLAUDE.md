# Bresleveloper Skills

Personal Claude Code skills, kept in GitHub so they can be reused on any machine.

## Layout

- Every skill is one folder under `skills/`, named in lowercase kebab-case, for example `skills/minimal-ai-transcribe/`.
- Each skill folder has a `SKILL.md` whose frontmatter has `name` and `description`, plus the scripts and references the skill needs.
- When the user gives a skill from `~/.claude/skills/`, copy its folder into `skills/` and leave the global copy alone.
- A renamed skill changes in three places together: the folder name, the `name:` field, and its link in `README.md`.

## Keep it private

- Never commit secrets: API keys, tokens, passwords, `.env` files, credentials.
- Never commit personal details: user names, emails, or absolute paths that contain a user name. Use `$HOME` or a placeholder such as `<name>` instead.
- Never commit `__pycache__` or other generated files.

## README.md is required

- `README.md` must always exist and list every skill under `skills/`.
- Each skill gets one line: a link to its folder, then one short sentence on what it does.
  Format: `- [skill-name](skills/skill-name/) — what it does.`
- Keep the list in alphabetical order by skill name.
- When a skill is added, renamed, removed, or its purpose changes, update `README.md` in the same change.

## Git

- Use the `master` branch only. Do not create other branches.
- Remote `origin`: https://github.com/bresleveloper/Bresleveloper-Skills.git
- Commit and push to `origin master` when the user asks to save a skill.
