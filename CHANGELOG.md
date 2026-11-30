# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [1.1.1] - 2026-11-30

### Fixed
- The context segment's maximum now reflects the auto-compact window instead of the model's full context window. The value is read from `CLAUDE_CODE_AUTO_COMPACT_WINDOW`, or from `autoCompactWindow` (per-model under `modelSettings`, or top-level) in the project and user settings files. With `"auto"` or no setting, the full window is shown as before.

## [1.1.0] - 2026-09-16

### Removed
- `legacy/billing-fetch-cookie.py`. The browser-cookie approach is superseded by the keychain OAuth fetcher and is no longer needed for reference.

## [1.0.0] - 2026-09-16

Initial versioned release. Consolidates the status line as it evolved before versioning was introduced.

### Added
- Two-line status bar in the Oh My Zsh "robbyrussell" style: directory, model, effort and git state on line 1; usage stats on line 2.
- Model name shown with its own color; effort level colored per level (`low`, `medium`, `high`, `xhigh`, `max`).
- Context usage shown as `used/total tok`.
- 5-hour and 7-day plan limits with time-to-reset.
- Model-scoped weekly limit (default: Fable) shown as `7d-fbl`, read from Claude Code's payload when present and otherwise from the usage endpoint via `billing-fetch.py`.
- Extra-usage spend vs limit label (e.g. `$300.25/500:60%`).
- Attention colors: tokens (normal <140k, medium 140–200k, high 200–300k, critical >300k) and percentages (normal <60%, medium 60–80%, high 80–90%, critical >90%).
- `billing-fetch.py` authenticates with Claude Code's own OAuth token from the macOS keychain and uses only the Python standard library.
- `install.sh` / `uninstall.sh`, a `fixtures/sample-input.json` for local rendering, and `scripts/release.sh`.
- `legacy/billing-fetch-cookie.py`: the previous browser-cookie based fetcher, kept for reference only (removed in 1.1.0).

### Removed
- Context percentage, session cost and estimated next-message cost from line 2.
