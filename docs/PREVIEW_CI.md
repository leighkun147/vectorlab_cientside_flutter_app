# Flutter Web PR previews (Cloudflare Pages)

Vercel-like preview URLs on every PR — **Cloudflare Pages**, not Firebase Hosting  
(same Cloudflare account family as `vectorlab-backend-cloudflare` / orchestrator).

## Why Cloudflare (not Firebase)

| | Cloudflare Pages | Firebase Hosting |
|--|------------------|------------------|
| Fits VectorLab stack | Yes (already on CF) | Extra vendor |
| PR preview URLs | Yes (`*.pages.dev`) | Yes (preview channels) |
| Secrets | `CLOUDFLARE_API_TOKEN` + account id | Firebase service account JSON |

Workflow: [`.github/workflows/pr_preview.yml`](../.github/workflows/pr_preview.yml)

## One-time setup

### 1. Create the Pages project

```bash
npx wrangler pages project create vectorlab-flutter --production-branch=main
```

Or in the dashboard: **Workers & Pages → Create → Pages → Direct Upload** named `vectorlab-flutter`.

### 2. GitHub Actions secrets

Repo → **Settings → Secrets and variables → Actions**:

| Secret | Where to get it |
|--------|-----------------|
| `CLOUDFLARE_ACCOUNT_ID` | Dashboard URL `dash.cloudflare.com/<ACCOUNT_ID>/…` or Workers overview |
| `CLOUDFLARE_API_TOKEN` | [Create token](https://dash.cloudflare.com/profile/api-tokens) → template **Edit Cloudflare Workers** (needs **Account → Cloudflare Pages → Edit**) |

### 3. Default branch / PRs

Previews run on PRs targeting `main` or `feat/tma-flutter-mirror`.  
Production deploy runs on pushes to `main`.

Open a PR after secrets are set; the bot comments with the preview URL.

## Local preview (no CI)

```bash
flutter pub get
flutter build web --release --dart-define=ALLOW_DEMO_PACKS=true
npx wrangler pages deploy build/web --project-name=vectorlab-flutter --branch=local-dev
```

## Note on auth

Previews use the **same** live TMA Worker/Orchestrator URLs (read-only from this client).  
We do not deploy or modify those Workers for Flutter. Demo packs remain enabled in CI builds.
