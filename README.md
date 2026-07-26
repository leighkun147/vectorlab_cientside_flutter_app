# VectorLab Client (Flutter)

Native Flutter equivalent of the VectorLab **Telegram Mini App** client
(`vectorlab--telegram / client-side code`).

Same product surface:

- **Study** — grade → subject → chapter sprints (+ quiz HUD / summary)  
- **Community** — live duels + olympiad hub  
- **Rankings** — national XP leaderboard  
- **Exams** — practice / mock exam packs  
- **Profile** — XP, streak, credits, settings  

Auth differs from the TMA (no WebApp `initData`). Flutter opens the Worker-hosted
Telegram Login Widget (`/auth/telegram-login`) and returns via `vectorlab://auth-callback`.
Demo packs still work without signing in.

Mirror bible: [`docs/TMA_FLUTTER_MIRROR_SPEC.md`](docs/TMA_FLUTTER_MIRROR_SPEC.md)  
PR web previews: [`docs/PREVIEW_CI.md`](docs/PREVIEW_CI.md) (Cloudflare Pages)

## Run

```bash
flutter pub get
flutter run \
  --dart-define=API_URL=https://vectorlab-backend-cloudflare.vectorlabs-dev.workers.dev \
  --dart-define=WORKER_URL=https://vectorlabs-orchestrator.vectorlabs-dev.workers.dev \
  --dart-define=ALLOW_DEMO_PACKS=true
```

With `ALLOW_DEMO_PACKS=true` (default), Study loads local demo questions when the Worker rejects unauthenticated pack requests — so you can exercise the full quiz UI before Telegram login is wired.

## Status

- Shell (header, glass bottom nav, toast) — live  
- Login gate + secure storage + API 401 kick client — live (CF session rotate endpoint still to deploy)  
- Study curriculum + chapter accordion + pack overlay + Quiz HUD + summary — live  
- Worker pack client + demo fallback — live  
- Mistake vault library — live  
- Exams catalog + timed exam + review (demo packs) — live  
- Community hub (Challenge Friends create/join, H2H duel, Olympiad hub) — live  
- National Rankings podium + cache + sticky self — live  
- Onboarding (grade / gender / phone 09+8) — live  
- Account settings (name, grade, phone, school, region, delete) — live  
- Offline session queue + bootstrap flush — live  
- Exams Worker `get-bundle` + Community battle `get-challenge` (demo fallback) — live  
- Live H2H matchmake/start/answer (+ demo fallback) — live (same `/api/h2h/*` as TMA)  
- Live olympiad register → exam (no keys on device) → submit — live (same olympiad APIs as TMA)  
- Flutter Telegram Login Widget + `auth_sessions` (shared CF Worker) — live  
- Flutter-only parallel auth backend — **not used**
- Visual parity pass vs TMA — next  
