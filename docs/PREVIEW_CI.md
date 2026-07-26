# Flutter Web PR previews (`workers.dev`)

Vercel-like preview URLs on every PR.

## Why `workers.dev` (not Firebase / not `pages.dev`)

| Host | On this network |
|------|-----------------|
| `*.pages.dev` | **Broken** — DNS returns `::1` / sinkhole (ISP block) |
| `*.workers.dev` | Works (same as the TMA API Worker) |
| Firebase Hosting | Extra vendor; not needed |

Workflow: [`.github/workflows/pr_preview.yml`](../.github/workflows/pr_preview.yml)  
Config: [`wrangler.jsonc`](../wrangler.jsonc) (Workers **static assets**, SPA fallback)

## Secrets (already set)

| Secret | Value |
|--------|--------|
| `CLOUDFLARE_ACCOUNT_ID` | `29899dc4da253bfc186abf6008474ddd` |
| `CLOUDFLARE_API_TOKEN` | Pages/Workers Edit token |

## Local deploy

```bash
flutter pub get
flutter build web --release --no-wasm-dry-run --pwa-strategy=none \
  --dart-define=ALLOW_DEMO_PACKS=true
npx wrangler deploy --name vectorlab-flutter-web
```

Open the printed `*.workers.dev` URL.

## Note

This Worker only hosts the Flutter **static web build**. It does **not** modify `vectorlab-backend-cloudflare` or the orchestrator.
