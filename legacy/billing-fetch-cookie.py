#!/usr/bin/env python3
"""
Fetches enterprise billing spend/limit from claude.ai and writes a cache file.
Called by statusline-command.sh in the background on every idle prompt.

Config: ~/.claude/billing.json
  { "session_key": "sk-ant-sid02-..." }

Cache: /tmp/cc-billing-cache.json
  { "ts": 1234567890, "label": "$1550.43/1650:94%",
    "fable": { "percent": 84, "resets_at": 1789722000 } }   # fable key absent if no such row

Org UUID is read from the Claude Code keychain credentials automatically.
cloudscraper is auto-installed into this script's venv on first run.

When the label disappears (403), the sessionKey cookie has expired.
Get a fresh one: browser DevTools → Application → Cookies → claude.ai → sessionKey.
The OAuth/keychain tokens do NOT work for this API endpoint.
"""
import sys, os, json, subprocess, time

# Auto-install cloudscraper into this venv if missing
try:
    import cloudscraper
except ImportError:
    subprocess.run([sys.executable, '-m', 'pip', 'install', 'cloudscraper', '-q'], check=True)
    import cloudscraper

BILLING_CONFIG = os.path.expanduser('~/.claude/billing.json')
BILLING_CACHE  = '/tmp/cc-billing-cache.json'

def get_session_key():
    if not os.path.exists(BILLING_CONFIG):
        return None
    with open(BILLING_CONFIG) as f:
        return json.load(f).get('session_key')

def get_org_uuid():
    result = subprocess.run(
        ['security', 'find-generic-password', '-s', 'Claude Code-credentials', '-w'],
        capture_output=True, text=True
    )
    if result.returncode != 0:
        return None
    try:
        return json.loads(result.stdout).get('organizationUuid')
    except json.JSONDecodeError:
        return None

def fetch_usage(session_key, org):
    scraper = cloudscraper.create_scraper(
        browser={'browser': 'chrome', 'platform': 'darwin', 'mobile': False}
    )
    scraper.cookies.set('sessionKey', session_key, domain='.claude.ai')
    scraper.headers.update({'content-type': 'application/json', 'accept': 'application/json'})
    r = scraper.get(f'https://claude.ai/api/organizations/{org}/usage', timeout=10)
    r.raise_for_status()
    return r.json()

def format_label(data):
    spend = data.get('spend', {})
    used  = spend.get('used', {})
    limit = spend.get('limit', {})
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

def fable_limit(data):
    """Weekly model-scoped row for Fable from limits[] → {percent, resets_at (epoch)} or None."""
    from datetime import datetime
    for row in data.get('limits') or []:
        if not isinstance(row, dict):
            continue
        name = (((row.get('scope') or {}).get('model') or {}).get('display_name') or '')
        if 'fable' not in name.lower():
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
        return {'percent': pct, 'resets_at': epoch}
    return None

def main():
    session_key = get_session_key()
    if not session_key:
        sys.exit(1)
    org = get_org_uuid()
    if not org:
        sys.exit(1)
    data  = fetch_usage(session_key, org)
    if os.environ.get('BILLING_DEBUG'):
        print(json.dumps(data, indent=2), file=sys.stderr)
    label = format_label(data)
    fable = fable_limit(data)
    if not label and not fable:
        sys.exit(1)
    cache = {'ts': int(time.time())}
    if label:
        cache['label'] = label
    if fable:
        cache['fable'] = fable
    tmp = BILLING_CACHE + '.tmp'
    with open(tmp, 'w') as f:
        json.dump(cache, f)
    os.replace(tmp, BILLING_CACHE)

if __name__ == '__main__':
    main()
