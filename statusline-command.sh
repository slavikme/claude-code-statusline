#!/usr/bin/env bash
# Claude Code status line — robbyrussell Oh My Zsh theme style
# https://github.com/slavikme/claude-code-statusline
STATUSLINE_VERSION="1.1.1"

# Model-scoped weekly limit to surface (matched case-insensitively against the
# server's display name) and the short label used for it on the bar.
SCOPED_MODEL="${CC_SCOPED_MODEL:-Fable}"
SCOPED_LABEL="${CC_SCOPED_LABEL:-7d-fbl}"

ESC=$'\033'
BILLING_CACHE="/tmp/cc-billing-cache.json"   # written by ~/.claude/billing-fetch.py

# Attention-level colors for usage stats
C_NORMAL="${ESC}[2m"        # dim          — nothing to see
C_MEDIUM="${ESC}[0;33m"     # yellow       — keep an eye on it
C_HIGH="${ESC}[0;91m"       # bright red   — attention needed
C_CRIT="${ESC}[1;97;41m"    # white on red — critical
RST="${ESC}[0m"
DIM="${ESC}[2m"

# Token thresholds: normal <140k, medium 140–200k, high 200–300k, critical >300k
token_color() {
  local t=$1
  if   [ "$t" -lt 140000 ]; then printf '%s' "$C_NORMAL"
  elif [ "$t" -lt 200000 ]; then printf '%s' "$C_MEDIUM"
  elif [ "$t" -le 300000 ]; then printf '%s' "$C_HIGH"
  else                           printf '%s' "$C_CRIT"
  fi
}

# Percentage thresholds: normal <60, medium 60–80, high 80–90, critical >90
pct_color() {
  local lvl
  lvl=$(echo "$1" | awk '{ if ($1 < 60) print "normal"; else if ($1 < 80) print "medium"; else if ($1 <= 90) print "high"; else print "crit" }')
  case "$lvl" in
    normal) printf '%s' "$C_NORMAL" ;;
    medium) printf '%s' "$C_MEDIUM" ;;
    high)   printf '%s' "$C_HIGH" ;;
    *)      printf '%s' "$C_CRIT" ;;
  esac
}

# Wrap a "name:pct%(reset)" label in the color for pct
color_pct_label() {  # $1 = pct, $2 = label
  printf '%s%s%s' "$(pct_color "$1")" "$2" "$RST"
}

# Auto-compact window in tokens, resolved the way Claude Code does: the
# CLAUDE_CODE_AUTO_COMPACT_WINDOW env var wins, then settings files from most to
# least specific, where modelSettings.<model>.autoCompactWindow beats the
# top-level autoCompactWindow within one file. The payload does not carry this
# value. Prints nothing for "auto" or when unset, so the caller keeps the full
# window.
autocompact_window() {  # $1 = model id, $2 = project dir
  local env_val="${CLAUDE_CODE_AUTO_COMPACT_WINDOW:-}"
  case "$env_val" in
    ''|*[!0-9]*) ;;
    *) printf '%s' "$env_val"; return ;;
  esac
  [ -n "$env_val" ] && return   # "auto" or other non-numeric: model default

  # Keys match the canonical model name, so drop "[1m]" and a date suffix.
  local key="${1%%\[*}"
  key=$(printf '%s' "$key" | sed -E 's/-[0-9]{8}$//')
  local f v
  for f in "$2/.claude/settings.local.json" "$2/.claude/settings.json" \
           "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"; do
    [ -r "$f" ] || continue
    v=$(jq -r --arg m "$key" '.modelSettings[$m].autoCompactWindow // .autoCompactWindow // empty' "$f" 2>/dev/null)
    [ -z "$v" ] && continue
    case "$v" in *[!0-9]*) return ;; esac   # "auto"
    printf '%s' "$v"; return
  done
}

input=$(cat)
# echo "$input" > /tmp/cc-statusline.json  # debug: inspect JSON fields

cwd=$(echo "$input" | jq -r '.cwd // .workspace.current_dir')
model=$(echo "$input" | jq -r '.model.display_name')
input_tokens=$(echo "$input" | jq -r '.context_window.total_input_tokens // empty')
max_tokens=$(echo "$input" | jq -r '.context_window.context_window_size // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
model_id=$(echo "$input" | jq -r '.model.id // empty')
project_dir=$(echo "$input" | jq -r '.workspace.project_dir // .workspace.current_dir // .cwd // empty')
# Show the auto-compact window as the max when it is smaller than the real window.
ac_window=$(autocompact_window "$model_id" "$project_dir")
if [ -n "$ac_window" ] && [ -n "$max_tokens" ] && [ "$ac_window" -lt "${max_tokens%.*}" ]; then
  max_tokens=$ac_window
fi
session_cost=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
effort=$(echo "$input" | jq -r '.effort.level // empty')
five_hour_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
five_hour_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
seven_day_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
seven_day_reset=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')
# Model-scoped 7d window: rate_limits.model_scoped[] entry whose display_name matches SCOPED_MODEL.
# resets_at there is an ISO 8601 string (unlike the unix ints above), so convert to epoch in jq.
fable_pct=$(echo "$input" | jq -r --arg m "$SCOPED_MODEL" '[.rate_limits.model_scoped[]? | select(.display_name | test($m; "i"))][0].utilization // empty')
fable_reset=$(echo "$input" | jq -r --arg m "$SCOPED_MODEL" '[.rate_limits.model_scoped[]? | select(.display_name | test($m; "i"))][0].resets_at // empty
  | if type == "string" then (sub("\\.[0-9]+"; "") | fromdateiso8601) else . end')

dir_name=$(basename "$cwd")

# Git branch and dirty state
branch=$(git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null || git -C "$cwd" rev-parse --short HEAD 2>/dev/null)

if [ -n "$branch" ]; then
  dirty=$(git -C "$cwd" status --porcelain 2>/dev/null)
  if [ -n "$dirty" ]; then
    git_info=" ${ESC}[1;34mgit:(${ESC}[0;31m${branch}${ESC}[1;34m) ${ESC}[0;33m✗${ESC}[0m"
  else
    git_info=" ${ESC}[1;34mgit:(${ESC}[0;31m${branch}${ESC}[1;34m)${ESC}[0m"
  fi
else
  git_info=""
fi

# Model + effort (e.g. "Sonnet 4.6·high") — shown on line 1 after the directory.
# Model name (incl. version) gets its own color; each effort level gets its own.
MODEL_COLOR="${ESC}[1;35m"          # bold magenta
case "$effort" in
  low)    effort_color="${ESC}[0;32m" ;;   # green
  medium) effort_color="${ESC}[0;33m" ;;   # yellow
  high)   effort_color="${ESC}[0;91m" ;;   # bright red (orange-ish)
  xhigh)  effort_color="${ESC}[1;31m" ;;   # bold red
  max)    effort_color="${ESC}[1;95m" ;;   # bold bright magenta
  *)      effort_color="${ESC}[0;37m" ;;   # grey fallback
esac

model_label=" ${MODEL_COLOR}${model}${ESC}[0m"
if [ -n "$effort" ]; then
  model_label="${model_label}${ESC}[2m·${ESC}[0m${effort_color}${effort}${ESC}[0m"
fi

# Context: "55k/200k tok"
ctx_label=""
if [ -n "$input_tokens" ] && [ -n "$max_tokens" ]; then
  ctx_label=$(echo "$input_tokens $max_tokens" | awk '$2 > 0 {
    ifmt = ($1 < 1000) ? sprintf("%d",  $1) : sprintf("%dk",  int($1/1000))
    mfmt = ($2 < 1000) ? sprintf("%d",  $2) : sprintf("%dk",  int($2/1000))
    printf "%s/%s tok", ifmt, mfmt
  }')
  [ -n "$ctx_label" ] && ctx_label="$(token_color "${input_tokens%.*}")${ctx_label}${RST}"
elif [ -n "$used_pct" ]; then
  ctx_label="$(pct_color "$used_pct")$(printf '%.1f%%' "$used_pct")${RST}"
fi

# Session total cost — 2 decimals if ≥ $1, 4 decimals otherwise
cost_label=""
if [ -n "$session_cost" ]; then
  cost_label=$(echo "$session_cost" | awk '{
    printf ($1 >= 1) ? "$%.2f" : "$%.4f", $1
  }')
fi

# Estimated cost of next message:
#   total_input_tokens → all read from cache at $0.30/MTok
#   + ~200 fresh input tokens at $3.00/MTok
#   + ~1 000 output tokens at $15.00/MTok
#   (approximate enterprise Sonnet 4.6 pricing)
est_label=""
if [ -n "$input_tokens" ]; then
  est_label=$(echo "$input_tokens" | awk '{
    total = $1 * 0.30 / 1000000 + 200 * 3.00 / 1000000 + 1000 * 15.00 / 1000000
    printf (total >= 0.01) ? "~$%.3f/next" : "~$%.4f/next", total
  }')
fi

# 5h / 7d rate-limit usage — only present in the JSON for Pro/Max/Team accounts,
# and only after the first API response in a session.
fmt_reset_duration() {
  local seconds_left="$1"
  echo "$seconds_left" | awk '{
    d = int($1 / 86400)
    h = int(($1 % 86400) / 3600)
    m = int(($1 % 3600) / 60)
    if (d > 0)      printf "%dd%dh", d, h
    else if (h > 0) printf "%dh%dm", h, m
    else            printf "%dm", m
  }'
}

# Trim floating-point noise (e.g. 7.000000000000001) to at most 1 decimal place
fmt_pct() {
  echo "$1" | awk '{ printf "%.1f", $1 }' | sed -E 's/\.0$//'
}

rate_limit_label=""
if [ -n "$five_hour_pct" ]; then
  rate_limit_label="5h:$(fmt_pct "$five_hour_pct")%"
  if [ -n "$five_hour_reset" ]; then
    reset_in=$(( five_hour_reset - $(date +%s) ))
    if [ "$reset_in" -gt 0 ]; then
      rate_limit_label="${rate_limit_label}($(fmt_reset_duration "$reset_in"))"
    fi
  fi
  rate_limit_label=$(color_pct_label "$five_hour_pct" "$rate_limit_label")
fi
if [ -n "$seven_day_pct" ]; then
  seven_day_label="7d:$(fmt_pct "$seven_day_pct")%"
  if [ -n "$seven_day_reset" ]; then
    reset_in=$(( seven_day_reset - $(date +%s) ))
    if [ "$reset_in" -gt 0 ]; then
      seven_day_label="${seven_day_label}($(fmt_reset_duration "$reset_in"))"
    fi
  fi
  seven_day_label=$(color_pct_label "$seven_day_pct" "$seven_day_label")
  if [ -n "$rate_limit_label" ]; then
    rate_limit_label="${rate_limit_label} · ${seven_day_label}"
  else
    rate_limit_label="$seven_day_label"
  fi
fi
# Fallback: Claude Code only emits model_scoped when a remote allowlist flag is set,
# so read the model row cached by billing-fetch.py (same usage endpoint).
if [ -z "$fable_pct" ] && [ -f "$BILLING_CACHE" ]; then
  fable_pct=$(jq -r '.scoped.percent // empty' "$BILLING_CACHE" 2>/dev/null)
  fable_reset=$(jq -r '.scoped.resets_at // empty' "$BILLING_CACHE" 2>/dev/null)
fi
if [ -n "$fable_pct" ]; then
  fable_label="${SCOPED_LABEL}:$(fmt_pct "$fable_pct")%"
  if [ -n "$fable_reset" ]; then
    reset_in=$(( fable_reset - $(date +%s) ))
    if [ "$reset_in" -gt 0 ]; then
      fable_label="${fable_label}($(fmt_reset_duration "$reset_in"))"
    fi
  fi
  fable_label=$(color_pct_label "$fable_pct" "$fable_label")
  if [ -n "$rate_limit_label" ]; then
    rate_limit_label="${rate_limit_label} · ${fable_label}"
  else
    rate_limit_label="$fable_label"
  fi
fi

# Extra-usage spend vs limit — fetched via ~/.claude/billing-fetch.py using Claude Code's
# own OAuth token from the keychain (stdlib only, no cookie or venv needed).
# Refreshed in the background on every idle (each time the user can enter a prompt).
BILLING_FETCH="$HOME/.claude/billing-fetch.py"

billing_label=""
if [ -f "$BILLING_FETCH" ]; then
  ( CC_SCOPED_MODEL="$SCOPED_MODEL" python3 "$BILLING_FETCH" &>/dev/null ) &

  billing_label=$(jq -r '.label // empty' "$BILLING_CACHE" 2>/dev/null)
  if [ -n "$billing_label" ]; then
    billing_pct=${billing_label##*:}; billing_pct=${billing_pct%\%}
    case "$billing_pct" in
      ''|*[!0-9.]*) billing_label="${C_NORMAL}${billing_label}${RST}" ;;
      *)            billing_label=$(color_pct_label "$billing_pct" "$billing_label") ;;
    esac
  fi
fi

# Assemble dot-separated info string
SEP="${DIM} · ${RST}"
# rate_limit_label was joined with plain " · " internally; dim those separators too
rate_limit_label=${rate_limit_label// · /${SEP}}
info=""
[ -n "$ctx_label" ]        && info="${ctx_label}"
[ -n "$rate_limit_label" ] && info="${info:+${info}${SEP}}${rate_limit_label}"
[ -n "$billing_label" ]    && info="${info:+${info}${SEP}}${billing_label}"

line2=""
[ -n "$info" ] && line2="   ${DIM}[${RST}${info}${DIM}]${RST}"
printf "\033[1;32m➜\033[0m  \033[0;36m%s\033[0m%s%s\n%s" "$dir_name" "$model_label" "$git_info" "$line2"
