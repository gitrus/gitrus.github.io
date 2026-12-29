# [pages.gitrus.dev](https://pages.gitrus.dev/)

Gitrus personal blog/website.
Created to share thoughts and essential, strictly opinionated resources from mentoring Python developers on the Middle Python Developer course at Praktikum.

## Deployments

The same `main` branch is built twice, by two independent workflows. Each copy
is self-contained: it links only to its own origin, so either keeps working if
the other host is down.

| | Primary | Secondary |
|---|---|---|
| URL | https://pages.gitrus.dev | `https://gitrus-pages.<subdomain>.workers.dev` |
| Host | GitHub Pages (`gh-pages` branch, `static/CNAME`) | Cloudflare Workers, static assets only |
| Workflow | `.github/workflows/main.yml` | `.github/workflows/cloudflare.yml` |
| Base URL | `base_url` in `config.toml` | `zola build --base-url "$CLOUDFLARE_BASE_URL"` |
| Indexing | Allowed | `X-Robots-Tag: noindex` |

- `main.yml`: on pull requests, builds and checks links with a read-only token.
  On `main` (push or manual run), builds, checks links and pushes to `gh-pages`.
- `cloudflare.yml`: on `main` (push or manual run), when `CLOUDFLARE_ENABLED`
  is `true`: builds with the Cloudflare base URL, runs
  `scripts/prepare-cloudflare.sh` (removes `CNAME`, adds `_headers`, fails if
  anything still points at `pages.gitrus.dev`), deploys with Wrangler, then runs
  `scripts/smoke-test.sh` against the live URL. It never runs for pull
  requests, and it doesn't depend on `main.yml` succeeding.

Both use the same pinned Zola (`shalzz/zola-deploy-action@v0.23.6`) and the
Apollo theme at its committed submodule revision.

## Dev guide
Built with [Zola](https://www.getzola.org/) static site generator.

```bash
# First clone: fetch the Apollo theme at the committed revision
git submodule update --init --recursive

# Build the site
zola build

# Start development server
zola serve --port 1111
```

### Reproduce the builds

```bash
# GitHub Pages (production): uses base_url from config.toml
zola build && zola check

# Cloudflare: build for a local origin, prepare, serve and test it
zola build --base-url http://localhost:8787
zola check --skip-external-links
scripts/prepare-cloudflare.sh http://localhost:8787
npx wrangler@4.177.0 deploy --dry-run    # validates wrangler.jsonc, no login needed
npx wrangler@4.177.0 dev --port 8787     # in another terminal
EXPECT_NOINDEX=true scripts/smoke-test.sh http://localhost:8787
```

`scripts/smoke-test.sh` works against any copy, e.g.
`scripts/smoke-test.sh https://pages.gitrus.dev`. It checks the main pages, the
legacy redirects (`/posts/...`, `/middle_dev_insights/...`) and that they
target the same origin, the sitemap, robots.txt, search index, stylesheet, and
that an unknown URL returns 404 with the custom page.

Run `git submodule status` before building: if it shows a `+`, your local
theme differs from the committed revision CI uses.

## Cloudflare setup

One-time setup in Cloudflare (none of this changes DNS or `pages.gitrus.dev`):

1. In the Cloudflare dashboard, open **Workers & Pages** once so the account
   has a `<subdomain>.workers.dev` subdomain. Note the subdomain and the
   **Account ID**.
2. Create an **Account API token** limited to this account, with
   **Workers Scripts: Edit**. The **Edit Cloudflare Workers** template also
   works, but grants more (KV, routes, and so on). The first deploy creates the
   `gitrus-pages` Worker, so the token must be allowed to create Workers.

Then in GitHub, **Settings → Secrets and variables → Actions**:

| Name | Kind | Value |
|---|---|---|
| `CLOUDFLARE_API_TOKEN` | Secret | The token from step 2 |
| `CLOUDFLARE_ACCOUNT_ID` | Variable | The Account ID |
| `CLOUDFLARE_BASE_URL` | Variable | `https://gitrus-pages.<subdomain>.workers.dev` (no trailing slash) |
| `CLOUDFLARE_ENABLED` | Variable | `true` |

Only the Wrangler deploy step receives the token. Never commit credentials.
Local Wrangler state goes to `.wrangler/`, which is ignored.

Run **Actions → Cloudflare Workers → Run workflow** on `main`, or push to
`main`. If something is missing or malformed, the first step fails and names
the setting.

**Disable:** set `CLOUDFLARE_ENABLED` to anything other than `true`, or delete
it. The workflow is then skipped, and GitHub Pages is unaffected. The Worker
keeps serving its last version; to take it down, run
`npx wrangler@4.177.0 delete` or turn off its `workers.dev` route in the
dashboard.

**Roll back a bad Cloudflare deploy:** `npx wrangler@4.177.0 rollback`
(needs Cloudflare credentials locally), or revert the commit on `main`.

**Verify independence:** `scripts/smoke-test.sh` checks that pages, assets and
redirects use the Cloudflare origin. For a manual check, open the
`workers.dev` URL with `pages.gitrus.dev` blocked (for example by pointing it
to `0.0.0.0` in `/etc/hosts`). The site, styles, search and old links should
still work.

### Promoting Cloudflare to production later

This setup gives two working copies, not automatic failover:
`pages.gitrus.dev` still resolves only to GitHub Pages. To make Cloudflare the
primary:

- Attach `pages.gitrus.dev` to the Worker as a custom domain (this moves DNS).
- Set `CLOUDFLARE_BASE_URL` to `https://pages.gitrus.dev`, and drop the
  `pages.gitrus.dev` check in `scripts/prepare-cloudflare.sh`, which would
  then fail.
- Remove `X-Robots-Tag: noindex` from `scripts/prepare-cloudflare.sh`.
- Decide whether GitHub Pages stays as a fallback (then give it the noindex
  role) or is turned off together with `static/CNAME`.

Both workflows run on GitHub Actions, so a GitHub outage still blocks new
deploys to either host, though already-deployed copies keep serving.

## Theme Updates (Apollo git submodule)
```bash
# Update Apollo theme to latest version
git submodule update --remote themes/apollo
# Commit the theme update
git add themes/apollo
git commit -m "update Apollo theme to latest version"
```

Zola version: CI pins `shalzz/zola-deploy-action@vX.Y.Z` in `.github/workflows/main.yml` and `.github/workflows/cloudflare.yml`.
Keep local `zola --version` equal to it. When upgrading (`brew upgrade zola`), bump the action tag in both files in the same commit.
