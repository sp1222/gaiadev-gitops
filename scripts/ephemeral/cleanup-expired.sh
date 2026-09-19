#!/usr/bin/env bash
set -euo pipefail

python3 - <<'PY'
import json
import subprocess
from datetime import datetime, timezone

now = datetime.now(timezone.utc)

try:
    output = subprocess.check_output(
        ['kubectl', 'get', 'applications.argoproj.io', '-A', '-l', 'ephemeral=true', '-o', 'json'],
        stderr=subprocess.DEVNULL,
        text=True,
    )
except subprocess.CalledProcessError:
    print('No ephemeral applications found or kubectl cannot reach the cluster.')
    raise SystemExit(0)

payload = json.loads(output)
items = payload.get('items', [])

for item in items:
    metadata = item.get('metadata', {})
    name = metadata.get('name')
    namespace = metadata.get('namespace')
    annotations = metadata.get('annotations') or {}
    expires_at = annotations.get('ephemeral.gaiadev.io/expires-at')
    if not expires_at:
        continue
    try:
        expires_dt = datetime.strptime(expires_at, '%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=timezone.utc)
    except ValueError:
        continue
    if expires_dt <= now:
        print(f"Expiring {namespace}/{name} ({expires_at})")
        subprocess.run(['kubectl', 'delete', 'application', name, '-n', namespace, '--ignore-not-found=true'], check=False)
        subprocess.run(['kubectl', 'delete', 'namespace', namespace, '--ignore-not-found=true'], check=False)
PY
