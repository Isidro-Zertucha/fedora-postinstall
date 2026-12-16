#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() { grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"; }
assert_not_contains() { if grep -Fq -- "$2" "$1"; then fail "did not expect '$2' in $1"; fi; }

# Probe must measure a real transfer (not a tiny metalink-only fetch) so TCP
# slow-start doesn't misclassify fast connections as slow.
assert_contains "$SCRIPT" '--range 0-1048575'
assert_contains "$SCRIPT" 'size_download'

# When the probe cannot collect a usable sample, default to moderate (4), not
# serial — a failed/blocked probe is not evidence of a slow connection.
assert_contains "$SCRIPT" 'if [[ "$size" -lt 65536 ]]; then'
assert_contains "$SCRIPT" 'echo 4'

# Only force serial when we actually measured a slow transfer on enough data.
assert_contains "$SCRIPT" 'Only force serial when we actually measured a slow transfer'

# User-facing messages must not claim "unstable network" for an inconclusive probe.
assert_not_contains "$SCRIPT" 'Slow/unstable network detected'
assert_contains "$SCRIPT" 'Slow network measured'
assert_contains "$SCRIPT" 'use --parallel N to override'

# --parallel override is still documented.
assert_contains "$SCRIPT" '--parallel N           Force dnf parallel downloads (1-20); default: auto-probe'

echo 'PASS: parallel download probe avoids false slow-network detection'
