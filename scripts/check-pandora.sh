#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-pandora-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -module-cache-path "$work/cache" MercuryRadio/Pandora/PandoraClient.swift Tests/PandoraChecks.swift -o "$work/check-pandora"
"$work/check-pandora" "$@"
