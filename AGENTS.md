# AGENTS.md

Guidance for AI coding agents (and humans) working on this repository.

## What this is

A Claude Code status line: `statusline-command.sh` renders two lines from the JSON payload Claude Code pipes to stdin, and `billing-fetch.py` fetches usage data the payload lacks and caches it for the script to read. See `README.md` for the user-facing description.

## Layout

| Path | Role |
|---|---|
| `statusline-command.sh` | The status line. Declares `STATUSLINE_VERSION`. Bash 3.2 compatible (macOS default). |
| `billing-fetch.py` | Background fetcher. Python standard library only. Writes `/tmp/cc-billing-cache.json`. |
| `install.sh`, `uninstall.sh` | Copy or symlink the two files into `~/.claude` and edit `settings.json`. |
| `scripts/release.sh` | Tags and publishes a GitHub release from the CHANGELOG section. |
| `fixtures/sample-input.json` | A representative payload for local rendering. |
| `CHANGELOG.md` | Keep a Changelog format. Every release has a section. |

## Hard rules

- **No personal information and no secrets, ever.** No names, emails, usernames other than the repo owner handle, organization names, hostnames, tokens, cookies, account or org identifiers, or real usage figures copied from someone's session. Use neutral placeholders (`/home/user/projects/my-app`, `$300.25/500:60%`) in docs and fixtures. Check every diff for this before committing.
- **Stay dependency-free.** `bash`, `jq`, `python3` standard library. Do not add pip packages, virtualenvs, or Node.
- **Never block rendering.** Anything that touches the network runs in the background and communicates through the cache file. The status line must render from stdin and local files alone.
- **Omit, do not fake.** A segment whose data is missing is left out. Never print placeholders like `--` or `0%`.
- **Reset colors per segment.** Every colored segment opens its own color and ends with `${RST}`. Separators are dimmed individually. Do not wrap the whole line in one attribute.
- **Read the payload defensively.** Fields appear and disappear between Claude Code versions and account types. Use `// empty` in jq and guard with `[ -n ... ]`.

## Testing a change

```bash
bash -n statusline-command.sh && python3 -m py_compile billing-fetch.py
bash statusline-command.sh < fixtures/sample-input.json | cat -v
```

Exercise threshold boundaries by editing the fixture values (tokens at 139999/140000/200001/300001, percentages at 59/60/80/90/91). To test against a live payload, temporarily uncomment the debug `echo "$input" > /tmp/cc-statusline.json` line, start a session, then pipe that file in. Re-comment it before committing.

## Release process

Every change to the status line ships as a release. Do all of these, in order:

1. Branch from `main`.
2. Make the change.
3. Bump `STATUSLINE_VERSION` in `statusline-command.sh` following SemVer: patch for fixes and cosmetic tweaks, minor for new segments, options or removed segments, major for changes that break `install.sh`, the cache format, or configuration variables.
4. Add a `## [X.Y.Z] - YYYY-MM-DD` section at the top of `CHANGELOG.md` with `Added` / `Changed` / `Fixed` / `Removed` subsections as needed. Write for users, not for the diff.
5. Update `README.md` if a segment, color, threshold, option or requirement changed.
6. Commit, push the branch, and open a pull request whose description summarizes the change and quotes the new CHANGELOG section.
7. Merge the PR into `main`.
8. On `main`, run `scripts/release.sh`. It verifies the tree is clean and in sync, that the CHANGELOG has the section, tags `vX.Y.Z`, pushes the tag and creates the GitHub release with that section as notes.
9. If the local install is a copy rather than a symlink, run `./install.sh` again to deploy.

Do not tag or release by hand, and do not release from a branch.

## Style

- Comments explain why, not what. Keep the thresholds and color tables readable at a glance.
- Prefer small, single-purpose shell functions (`fmt_pct`, `token_color`, `color_pct_label`) over inline logic.
- Use `printf` over `echo -e`. Use `$'\033'` for the escape byte.
