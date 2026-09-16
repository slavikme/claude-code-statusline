#!/usr/bin/env python3
"""
https://github.com/slavikme/claude-code-statusline

Fetches plan usage (extra-usage spend, per-model weekly limits) and writes a cache file.
Called by statusline-command.sh in the background on every idle prompt.

Auth: Claude Code's own OAuth access token, read from the macOS keychain entry
      "Claude Code-credentials" (the CLI keeps it refreshed while running).
      No browser cookie or third-party HTTP library needed.

Endpoint: GET https://api.anthropic.com/api/oauth/usage  (same one the CLI's /usage uses)

Cache: /tmp/cc-billing-cache.json
  { "ts": 1234567890, "label": "$300.25/500:60%",
    "scoped": { "name": "Fable", "percent": 84, "resets_at": 1789722000 } }  # absent if no such row

Env:   CC_SCOPED_MODEL  model display name to look for in limits[] (default "Fable")
       BILLING_DEBUG=1  prints the raw response to stderr.
"""
import sys, os, json, subprocess, time, urllib.request, urllib.error
from datetime import datetime

BILLING_CACHE = '/tmp/cc-billing-cache.json'
SCOPED_MODEL  = os.environ.get('CC_SCOPED_MODEL', 'Fable')
USAGE_URL     = 'https://api.anthropic.com/api/oauth/usage'
KEYCHAIN_SVC  = 'Claude Code-credentials'

def get_access_token():
    result = subprocess.run(
        ['security', 'find-generic-password', '-s', KEYCHAIN_SVC, '-w'],
        capture_output=True, text=True
    )
    if result.returncode != 0:
        return None
    try:
        return json.loads(result.stdout).get('claudeAiOauth', {}).get('accessToken')
    except json.JSONDecodeError:
        return None

def fetch_usage(token):
    req = urllib.request.Request(USAGE_URL, headers={
        'Authorization': f'Bearer {token}',
        'anthropic-beta': 'oauth-2025-04-20',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
    })
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)

def format_label(data):
    spend = data.get('spend') or {}
    used  = spend.get('used') or {}
    limit = spend.get('limit') or {}
    if not used or not limit:
        return None
    exp       = used.get('exponent', 2)
    used_usd  = used['amount_minor'] / (10 ** exp)
    limit_usd = limit['amount_minor'] / (10 ** exp)
    if limit_usd <= 0:
        return f'${used_usd:.2f}'
    pct       = used_usd / limit_usd * 100
    limit_fmt = str(int(limit_usd)) if limit_usd == int(limit_usd) else f'{limit_usd:.2f}'
    return f'${used_usd:.2f}/{limit_fmt}:{pct:.0f}%'

def scoped_limit(data):
    """Weekly model-scoped row for SCOPED_MODEL from limits[] → {name, percent, resets_at (epoch)} or None."""
    for row in data.get('limits') or []:
        if not isinstance(row, dict):
            continue
        name = (((row.get('scope') or {}).get('model') or {}).get('display_name') or '')
        if SCOPED_MODEL.lower() not in name.lower():
            continue
        pct = row.get('percent')
        if pct is None:
            return None
        reset = row.get('resets_at')
        epoch = None
        if isinstance(reset, str):
            try:
                epoch = int(datetime.fromisoformat(reset.replace('Z', '+00:00')).timestamp())
            except ValueError:
                pass
        elif isinstance(reset, (int, float)):
            epoch = int(reset)
        return {'name': name, 'percent': pct, 'resets_at': epoch}
    return None

def main():
    token = get_access_token()
    if not token:
        sys.exit(1)
    try:
        data = fetch_usage(token)
    except (urllib.error.URLError, OSError, json.JSONDecodeError) as e:
        if os.environ.get('BILLING_DEBUG'):
            print(f'fetch failed: {e}', file=sys.stderr)
        sys.exit(1)
    if os.environ.get('BILLING_DEBUG'):
        print(json.dumps(data, indent=2), file=sys.stderr)
    label = format_label(data)
    scoped = scoped_limit(data)
    if not label and not scoped:
        sys.exit(1)
    cache = {'ts': int(time.time())}
    if label:
        cache['label'] = label
    if scoped:
        cache['scoped'] = scoped
    tmp = BILLING_CACHE + '.tmp'
    with open(tmp, 'w') as f:
        json.dump(cache, f)
    os.replace(tmp, BILLING_CACHE)

if __name__ == '__main__':
    main()
