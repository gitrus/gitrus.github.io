#!/usr/bin/env bash
# Smoke-test a served copy of the site: deployed, or local via `wrangler dev`.
#
#   scripts/smoke-test.sh BASE_URL
#
# BASE_URL is the origin the site was built for (zola --base-url).
# EXPECT_NOINDEX=true   also require the X-Robots-Tag: noindex header
# ATTEMPTS=N            rerun the whole suite up to N times (default 1),
# RETRY_DELAY=S         S seconds apart (default 10), while a deploy propagates
set -uo pipefail

base="${1:?usage: $0 BASE_URL}"
base="${base%/}"
attempts="${ATTEMPTS:-1}"
delay="${RETRY_DELAY:-10}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
failures=0

fail() {
  echo "FAIL $1: $2"
  failures=$((failures + 1))
}

# check PATH STATUS NEEDLE: GET without following redirects; expect STATUS and
# a body containing NEEDLE.
check() {
  local path="$1" want="$2" needle="$3" got
  if ! got="$(curl -sS --max-time 15 -o "$tmp/body" -D "$tmp/headers" \
    -w '%{http_code}' "$base$path")"; then
    fail "$path" "request failed"
    return
  fi
  if [[ "$got" != "$want" ]]; then
    fail "$path" "status $got, want $want"
  elif ! grep -qF -- "$needle" "$tmp/body"; then
    fail "$path" "body lacks '$needle'"
  elif [[ "${EXPECT_NOINDEX:-}" == true ]] &&
    ! grep -qi '^x-robots-tag:.*noindex' "$tmp/headers"; then
    fail "$path" "no X-Robots-Tag: noindex header"
  else
    echo "ok   $path"
  fi
}

# page PATH: a rendered page whose stylesheet is served from this origin.
page() { check "$1" 200 "href=\"$base/main.css\""; }

# alias PATH TARGET: Zola redirect page (JS + meta refresh) to BASE+TARGET.
alias_to() { check "$1" 200 "url=$base$2\""; }

run_checks() {
  page /blog/
  page /blog/sync-logging/
  page /middle-dev/
  page /middle-dev/auth/jwt/
  page /middle-dev/ugc/distributed-consistency/

  alias_to / /blog/
  alias_to /posts/ /blog/
  alias_to /posts/sync-logging/ /blog/sync-logging/
  alias_to /middle_dev_insights/ /middle-dev/
  alias_to /middle_dev_insights/auth/jwt/ /middle-dev/auth/jwt/
  alias_to /middle_dev_insights/ugc/distributed-consistency/ \
    /middle-dev/ugc/distributed-consistency/

  check /sitemap.xml 200 "<loc>$base/blog/</loc>"
  check /robots.txt 200 "Sitemap: $base/sitemap.xml"
  check /search_index.en.js 200 "$base/blog/"
  check /main.css 200 "{"
  check /this-page-does-not-exist/ 404 "not found :("
}

for ((i = 1; i <= attempts; i++)); do
  failures=0
  run_checks
  if ((failures == 0)); then
    echo "All checks passed for $base"
    exit 0
  fi
  if ((i < attempts)); then
    echo "$failures check(s) failed, retrying in ${delay}s ($i/$attempts)"
    sleep "$delay"
  fi
done
echo "$failures check(s) failed for $base"
exit 1
