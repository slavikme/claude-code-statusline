# claude-code-statusline

A two-line status bar for [Claude Code](https://code.claude.com) that keeps the numbers you actually watch in view: context size, plan limits, the weekly limit of a specific model, and extra-usage spend. Each stat changes color as it approaches a threshold, so you notice before you hit a wall.

```
➜  my-app Fable 5.1·high git:(main) ✗
   [155k/1000k tok · 5h:13%(3h39m) · 7d:65%(2d4h) · 7d-fbl:84%(2d4h) · $300.25/500:60%]
```

Line 1 follows the Oh My Zsh `robbyrussell` theme: green arrow, current directory, model and effort, git branch with a `✗` when the tree is dirty.

Line 2 is a dot-separated list of usage stats, each colored by how close it is to its limit.

## What is shown

| Segment | Meaning | Source |
|---|---|---|
| `Fable 5.1·high` | Model and effort level. Model has a fixed color; each effort level has its own. | Claude Code payload |
| `155k/1000k tok` | Tokens in the context window vs the auto-compact window, or the full window size when no auto-compact window is set. | Claude Code payload, `CLAUDE_CODE_AUTO_COMPACT_WINDOW` or `autoCompactWindow` setting |
| `5h:13%(3h39m)` | 5-hour plan limit used, and time until it resets. | Claude Code payload |
| `7d:65%(2d4h)` | 7-day plan limit used, and time until it resets. | Claude Code payload |
| `7d-fbl:84%(2d4h)` | Weekly limit scoped to one model (default: Fable). | Payload if present, otherwise usage endpoint |
| `$300.25/500:60%` | Extra-usage spend vs monthly limit, and percentage. | Usage endpoint |

Segments whose data is unavailable are simply omitted.

## Colors

Effort level:

| Level | Color |
|---|---|
| low | green |
| medium | yellow |
| high | bright red |
| xhigh | bold red |
| max | bold bright magenta |

Attention thresholds (applied to every stat on line 2):

| Level | Tokens | Percentages | Color |
|---|---|---|---|
| normal | under 140k | under 60% | dim |
| medium | 140k to 200k | 60% to 80% | yellow |
| high | 200k to 300k | 80% to 90% | bright red |
| critical | over 300k | over 90% | white on red |

## Requirements

- Claude Code with a claude.ai subscription (Pro, Max, Team or Enterprise). Rate limits are not exposed for API-key sessions.
- `bash`, `jq`, `python3`.
- macOS for the spend and model-scoped segments. They are fetched with the OAuth token Claude Code stores in the macOS keychain. On other platforms the bar still renders everything else.

## Install

```bash
git clone https://github.com/slavikme/claude-code-statusline.git
cd claude-code-statusline
./install.sh
```

This copies `statusline-command.sh` and `billing-fetch.py` into `~/.claude/` and sets `statusLine` in `~/.claude/settings.json` (a backup is written to `settings.json.bak`). Start a new Claude Code session to see it.

To develop against the repo, install with symlinks instead so edits apply immediately:

```bash
./install.sh --link
```

Uninstall with `./uninstall.sh`.

## Configuration

The model-scoped segment is controlled by two variables at the top of `statusline-command.sh`, which also read environment variables:

| Variable | Default | Purpose |
|---|---|---|
| `CC_SCOPED_MODEL` | `Fable` | Display name of the model bucket to look for, matched case-insensitively. |
| `CC_SCOPED_LABEL` | `7d-fbl` | Label shown for that segment. |

For example, to track an Opus weekly limit instead:

```bash
CC_SCOPED_MODEL=Opus CC_SCOPED_LABEL=7d-opus
```

Colors and thresholds live in clearly marked blocks near the top of the script (`token_color`, `pct_color`, and the `C_*` constants).

## How it works

Claude Code runs the status line command on every refresh and pipes a JSON payload to it on stdin. The script reads the fields it needs with `jq` and prints two lines with ANSI colors.

Two values are not in that payload for most accounts: extra-usage spend, and per-model weekly limits. For those, the script launches `billing-fetch.py` in the background on each refresh. The fetcher reads Claude Code's OAuth access token from the keychain, calls the same usage endpoint that powers the `/usage` command, and writes a small cache file at `/tmp/cc-billing-cache.json`. The status line only ever reads that cache, so a slow or failed fetch never delays rendering.

## Testing locally

Pipe a sample payload into the script:

```bash
bash statusline-command.sh < fixtures/sample-input.json
```

To see the raw escape codes, append `| cat -v`. To strip colors, append `| sed 's/\x1b\[[0-9;]*m//g'`.

To inspect the usage endpoint response the fetcher sees:

```bash
BILLING_DEBUG=1 python3 billing-fetch.py
```

## Troubleshooting

- **No spend or model-scoped segment.** Run the debug command above. If it fails, make sure you are logged in to Claude Code with a claude.ai account and that the `security` command is available.
- **No rate-limit segments at all.** They appear only after the first API response in a session, and only for subscription accounts.
- **Colors look wrong.** The script uses standard 16-color ANSI codes and honors your terminal theme. The critical level uses a red background so it stands out regardless of theme.

## License

MIT. See [LICENSE](LICENSE).
