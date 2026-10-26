#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-radio-service-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library -swift-version 6 -module-cache-path "$work/cache" \
  MercuryRadio/Pandora/PandoraClient.swift MercuryRadio/Services/RadioSession.swift \
  Tests/RadioTestSupport.swift Tests/RadioSessionChecks.swift -o "$work/check-radio-service"
"$work/check-radio-service"
