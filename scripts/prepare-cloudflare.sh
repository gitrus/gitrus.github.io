#!/usr/bin/env bash
# Turn `zola build --base-url BASE_URL` output into the Cloudflare Workers copy.
#
#   scripts/prepare-cloudflare.sh BASE_URL [DIR]    # DIR defaults to public
#
# - removes CNAME (it belongs to GitHub Pages only)
# - adds _headers (noindex while Cloudflare is the secondary copy)
# - fails if the output still points at the production origin
set -euo pipefail

base="${1:?usage: $0 BASE_URL [DIR]}"
dir="${2:-public}"
prod="pages.gitrus.dev"

if [[ ! "$base" =~ ^https?://[^/[:space:]]+$ ]]; then
  echo "BASE_URL must be an origin without a path or trailing slash, got '$base'" >&2
  exit 1
fi
if [[ ! -f "$dir/index.html" ]]; then
  echo "$dir/index.html not found: run zola build --base-url $base first" >&2
  exit 1
fi

rm -f "$dir/CNAME"
cat > "$dir/_headers" <<'EOF'
/*
  X-Robots-Tag: noindex
  X-Content-Type-Options: nosniff
  Referrer-Policy: strict-origin-when-cross-origin
EOF

if grep -rlF "$prod" "$dir"; then
  echo "The files above reference $prod, so this copy would depend on GitHub Pages." >&2
  exit 1
fi
if ! grep -qF "url=$base/blog/\"" "$dir/index.html"; then
  echo "$dir/index.html does not redirect to $base/blog/: was it built with --base-url $base?" >&2
  exit 1
fi
echo "Prepared $dir for $base"
