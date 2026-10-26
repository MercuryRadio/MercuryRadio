#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-audio-proxy-checks.XXXXXX)
proxy_pid=
cleanup() {
  if [ -n "$proxy_pid" ]; then kill "$proxy_pid" 2>/dev/null || true; wait "$proxy_pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT
python3 Tests/AudioProxyFixture.py "$work/requests.json" "$work/port" > "$work/proxy.log" 2>&1 &
proxy_pid=$!
for attempt in {1..100}; do
  [ -f "$work/port" ] && break
  sleep 0.05
done
[ -f "$work/port" ] || { cat "$work/proxy.log"; exit 1; }
scripts/check-media.sh http://mercury-fixture.invalid/audio.wav --proxy-fixture-port "$(cat "$work/port")"
scripts/check-media.sh http://mercury-fixture.invalid/audio.wav --socks-fixture-port "$(cat "$work/port.socks")"
python3 - "$work/requests.json" <<'PY'
from pathlib import Path
import json
import sys
requests = json.loads(Path(sys.argv[1]).read_text())
assert len(requests) >= 2 and all(value.startswith("bytes=") for value in requests), requests
print("Loopback HTTP and SOCKS5 proxies verified: AVPlayer used the production resource loader and byte-range proxy requests")
PY
