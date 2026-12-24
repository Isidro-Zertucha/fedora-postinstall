#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}
assert_not_contains() {
    ! grep -Fq -- "$2" "$1" || fail "did not expect '$2' in $1"
}

# The resolver exists twice on purpose: once in the installer and once inside
# the heredoc that generates update-all. Both copies must behave identically.
awk -v dir="$TMP" '
    /^latest_github_asset\(\) \{/ { p=1; n++; out = dir "/fn-" n ".sh" }
    p { print > out }
    p && /^\}/ { p=0; close(out) }
' "$SCRIPT"
[[ -s "$TMP/fn-1.sh" && -s "$TMP/fn-2.sh" ]] || fail "could not extract both resolvers"

for n in 1 2; do
    {
        printf '%s\n' '#!/usr/bin/env bash' 'set -uo pipefail'
        cat "$TMP/fn-$n.sh"
        printf '%s\n' 'latest_github_asset "$1" "$2"'
    } > "$TMP/harness-$n.sh"
done

mkdir -p "$TMP/bin"
cat > "$TMP/bin/curl" <<'STUB'
#!/usr/bin/env bash
url=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -H) shift; printf 'HEADER %s\n' "$1" >> "$CURL_LOG" ;;
        -w) shift ;;
        -*) ;;
        *) url=$1 ;;
    esac
    shift
done
printf 'URL %s\n' "$url" >> "$CURL_LOG"
[[ "${CURL_FAIL:-0}" == 1 ]] && exit 22
printf '%s\n%s\n' "${FAKE_RELEASE_JSON:-}" "${HTTP_CODE:-200}"
STUB
chmod +x "$TMP/bin/curl"
export PATH="$TMP/bin:$PATH"

JSON='{"assets":[{"digest":"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","browser_download_url":"https://assets.invalid/app-1.x86_64.rpm"}]}'
EXPECTED=$'https://assets.invalid/app-1.x86_64.rpm\taaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'

run_resolver() {
    local n=$1 log="$TMP/curl-$1.log"
    local suffix="${RESOLVER_SUFFIX:--1.x86_64.rpm}"
    shift
    local -a token_env=()
    [[ -n "${GITHUB_TOKEN:-}" ]] && token_env=("GITHUB_TOKEN=$GITHUB_TOKEN")
    : > "$log"
    env PATH="$PATH" CURL_LOG="$log" \
        FAKE_RELEASE_JSON="${FAKE_RELEASE_JSON:-$JSON}" \
        HTTP_CODE="${HTTP_CODE:-200}" \
        CURL_FAIL="${CURL_FAIL:-0}" \
        "${token_env[@]}" \
        bash "$TMP/harness-$n.sh" "acme/app" "$suffix"
}

for n in 1 2; do
    log="$TMP/curl-$n.log"
    HTTP_CODE=200 CURL_FAIL=0

    unset GITHUB_TOKEN
    out=$(run_resolver "$n") || fail "resolver $n failed unauthenticated"
    [[ "$out" == "$EXPECTED" ]] || fail "resolver $n unexpected output: $out"
    assert_contains "$log" 'URL https://api.github.com/repos/acme/app/releases/latest'
    assert_not_contains "$log" 'Authorization'

    GITHUB_TOKEN='test-token'
    out=$(run_resolver "$n") || fail "resolver $n failed authenticated"
    [[ "$out" == "$EXPECTED" ]] || fail "resolver $n unexpected authenticated output: $out"
    assert_contains "$log" 'HEADER Authorization: Bearer test-token'
    [[ "$out" != *test-token* ]] || fail 'the token must not appear in resolver output'
    assert_not_contains "$log" 'assets.invalid'

    HTTP_CODE=403
    if out=$(run_resolver "$n" 2>"$TMP/err-$n-403"); then
        fail "resolver $n must fail on HTTP 403"
    fi
    assert_contains "$TMP/err-$n-403" 'GitHub API rate limit reached (HTTP 403)'
    assert_contains "$TMP/err-$n-403" 'Retry in an hour'
    assert_not_contains "$TMP/err-$n-403" 'GITHUB_TOKEN'

    HTTP_CODE=429
    if out=$(run_resolver "$n" 2>"$TMP/err-$n-429"); then
        fail "resolver $n must fail on HTTP 429"
    fi
    assert_contains "$TMP/err-$n-429" 'GitHub API rate limit reached (HTTP 429)'
    assert_contains "$TMP/err-$n-429" 'Retry in an hour'
    assert_not_contains "$TMP/err-$n-429" 'GITHUB_TOKEN'

    HTTP_CODE=404
    if out=$(run_resolver "$n" 2>"$TMP/err-$n-404"); then
        fail "resolver $n must fail on HTTP 404"
    fi
    assert_contains "$TMP/err-$n-404" 'Could not read the latest GitHub release for acme/app (HTTP 404)'
    assert_not_contains "$TMP/err-$n-404" 'rate limit'

    HTTP_CODE=200 CURL_FAIL=1
    if out=$(run_resolver "$n" 2>"$TMP/err-$n-network"); then
        fail "resolver $n must fail on curl error"
    fi
done

# A glob suffix matches the whole asset basename, so Kotlin can pick only the
# numerical kotlin-compiler-<version>.zip and skip the SPDX/sha256/GraalVM assets.
GLOB_JSON='{"assets":[{"digest":"sha256:1111111111111111111111111111111111111111111111111111111111111111","browser_download_url":"https://assets.invalid/kotlin-compiler-2.5.0.spdx.json"},{"digest":"sha256:2222222222222222222222222222222222222222222222222222222222222222","browser_download_url":"https://assets.invalid/kotlin-compiler-2.5.0.zip.sha256"},{"digest":"sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc","browser_download_url":"https://assets.invalid/kotlin-compiler-2.5.0.zip"},{"digest":"sha256:dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","browser_download_url":"https://assets.invalid/kotlin-compiler-graalvm-native-image-linux-x86_64-2.5.0.zip"}]}'
GLOB_EXPECTED=$'https://assets.invalid/kotlin-compiler-2.5.0.zip\tcccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
for n in 1 2; do
    out=$(HTTP_CODE=200 CURL_FAIL=0 RESOLVER_SUFFIX='kotlin-compiler-[0-9]*.zip' \
        FAKE_RELEASE_JSON="$GLOB_JSON" run_resolver "$n") ||
        fail "glob resolver $n failed"
    [[ "$out" == "$GLOB_EXPECTED" ]] ||
        fail "glob resolver $n unexpected output: $out"
done

echo 'PASS: both GitHub resolvers support GITHUB_TOKEN and explain 403/429'
