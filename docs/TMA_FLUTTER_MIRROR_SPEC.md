# VectorLab TMA → Flutter Mirror Spec

> Living document. Source of truth for product behavior:  
> `vectorlab--telegram/client-side code/` (vectorlab-tma).  
> Implementation target: this repo (`vectorlab_cientside_flutter_app`).

**Last updated:** 2026-09-10  
**Parity rule:** Flutter must be the same app — look, flows, APIs, write policy. A feature is “ported” only when its checklist rows are done.

---

## 1. Purpose

Port the Telegram Mini App into a native Flutter Android (and later iOS) client that:

- Shares the same Cloudflare Worker + D1 + Orchestrator/R2 + Upstash backend
- Keys users by `telegram_id`
- Matches TMA visual design (dark theme, Outfit, accent green `#2EE575`, glass nav)
- Keeps **minimize-db-writes**: play in memory; batch at quiz/session end

Auth handshake differs (no WebApp `initData` inside Flutter) — see §3.

---

## 2. System architecture

```
┌─────────────────┐     ┌─────────────────┐
│  TMA (React)    │     │ Flutter Android │
│  Vercel / CF    │     │  this repo      │
└────────┬────────┘     └────────┬────────┘
         │  Bearer JWT           │  Bearer JWT (+ session_id)
         ▼                       ▼
┌────────────────────────────────────────────┐
│  CF Worker  vectorlab-backend-cloudflare   │
│  D1 users / credits / sessions / auth      │
│  Upstash XP ranks                          │
└────────────────────┬───────────────────────┘
                     │
         ┌───────────┴───────────┐
         ▼                       ▼
┌─────────────────┐    ┌──────────────────────┐
│ Orchestrator    │    │ UI-config CDN        │
│ get-pack /      │    │ chapters / exams     │
│ get-bundle +    │    │                      │
│ credit ledger   │    │                      │
└─────────────────┘    └──────────────────────┘
```

**Backend rule (LOCKED):** Flutter uses the **exact same** production APIs as vectorlab-tma:

- Worker `vectorlab-backend-cloudflare` (unchanged)
- Orchestrator `vectorlabs-orchestrator` (unchanged)

Do **not** add Flutter-only routes, migrations, or Worker deploys for this client. Port UI/flows against the existing TMA contract.

**Do not use** legacy `vectorlab-api.duckdns.org` / Hetzner for new work.  
Default Flutter `API_URL` = `https://vectorlab-backend-cloudflare.vectorlabs-dev.workers.dev`.

---

## 3. Authentication (same backend as TMA)

### Identity

- Primary key: **`telegram_id`** → D1 `users.uid = telegram_{id}`
- TMA and Flutter map to the **same** user row and JWT issuer

### TMA (source of truth — live today)

1. `window.Telegram.WebApp.initData`
2. `POST /api/auth/telegram` `{ initData }`
3. Worker verifies WebApp HMAC → JWT (30d)

### Flutter

Flutter is **not** a Telegram WebApp, so it has no `initData`. It uses the Telegram **Login Widget** HMAC (different scheme from WebApp) on the shared Worker:

1. App opens `GET /auth/telegram-login` (Custom Tab / in-app browser)
2. Widget posts to `POST /api/auth/telegram-login`
3. Worker verifies widget HMAC → JWT + `auth_sessions` rotate → redirect `vectorlab://auth-callback?token=…`
4. Flutter stores JWT (same `telegram_{id}` user as TMA)

| Path | Status |
|------|--------|
| Call same APIs as TMA once a JWT exists | Yes |
| Demo packs / local UI without JWT | Yes (`ALLOW_DEMO_PACKS`) |
| `/api/auth/telegram-login`, `auth_sessions`, hosted Login page | **Shipped** on CF Worker |
| Paste/import a JWT issued by TMA (dev) | Optional |

See also root `TELEGRAM_AUTH_OPTIONS.md`.

---

## 4. App shell (ported)

| TMA | Flutter | Status |
|-----|---------|--------|
| `App.jsx` header Welcome + streak + wifi | `lib/features/shell/app_shell.dart` | Done |
| `BottomNav.jsx` 5 tabs glass | `vl_bottom_nav.dart` | Done |
| Hide nav on quiz/exam | `hideBottomNav` | Done |
| Toast | `toast_overlay.dart` | Done |
| Login gate | `features/auth/login_screen.dart` | Done (Telegram Widget + demo) |
| Secure session store | `data/session_storage.dart` | Done |
| API client + 401 handling | `data/api_client.dart` | Done (same TMA API base) |
| CF Worker telegram-login + auth_sessions | shared backend | Done |
| Onboarding overlay | `features/onboarding/onboarding_flow.dart` | Done (ET phone 09+8) |
| Account settings | `features/profile/account_settings_view.dart` | Done |
| Offline session queue | `data/session_pending_queue.dart` | Done |
| Exams `get-bundle` | `question_pack_service.loadExamBundle` | Done (Worker + demo) |
| Challenge lobby → battle pack | Community `_enterArena` | Done (Worker + demo) |
| Live H2H | `head_to_head_hub.dart` + `h2h_local_duel.dart` | Done (`pick-ghost` → `questions-by-ids` → local duel) |
| Live olympiad exam (no keys) | `olympiad_exam_view.dart` | Done (existing olympiad APIs) |
| Olympiad crash resume | — | Pending |
| Deep link `match_` / `challengeId_` | — | Pending |
| Visual parity pass vs TMA | shell / web title / nav glass | In progress |
| PR web preview CI | `.github/workflows/pr_preview.yml` | Done (Cloudflare Pages) |

**Tabs:** Study · Community · Rankings · Exams · Profile

**Theme tokens** (`VlColors`): bg `#000000`, secondary `#121214`, card `#1A1A1E`, text `#ECECED`, hint `#707075`, green `#2EE575`, blue `#2481CC`, red `#FF3B30`, orange `#FF9500`, purple `#AF52DE`. Font: Outfit.

---

## 5. Study flow (ported — UI + local/demo packs)

### Navigation

1. Grade carousel → Subject grid (2-col)
2. **Chapter grid** → **Chapter roadmap** (SVG mural + nodes / electron hubs)
3. Topic action sheet → **Practice** (quiz) or **Learn** (learning cards)
4. Pack load overlay → Quiz HUD / LearnCardViewer → Summary ring

### State (mirrors Zustand quiz slice)

`sessionId`, `sessionAnswerLog`, `quizQuestions`, `quizSessionLength`, `quizCurrentIndex`, `quizSelectedOption`, `quizIsLocked`, `quizScore` (+10 correct), `quizCorrectCount` / `Wrong`, `quizTotalTime`, `vault` (max 50), `selectedChapter`, `sheetTopic`, `learnSession`, `learnedByChapter`

### Pack loading

- Practice: `POST {WORKER_URL}/api/get-pack` `packType: study`
- Learn: `POST {WORKER_URL}/api/get-pack` `packType: learn` → `LearnCardViewer`
- Dev fallback: `ALLOW_DEMO_PACKS=true` loads `assets/data/demo_questions.json` when Worker returns 401/403/503

### Boot hydrate (one read — TMA parity)

`GET /api/boot` (Bearer) loads into memory in one shot:

| Boot field | Flutter store |
|------------|---------------|
| `uiConfigs.chapters` | `ChaptersRepository` (+ Study / Challenge / H2H chapter lists) |
| `uiConfigs.exams` / `exams_catalog` | `ExamsCatalogRepository` |
| `question_bank_counts` (also `uiConfigs.question_counts`) | `AppController.questionBankCounts` |
| profile, credits, economy, curriculum | `AppController` fields |

Challenge + H2H **available question counts** use `countAvailableFromBank` on the boot JSON (**0 D1** while configuring) — same as TMA `questionBankCounts.js`.

### Write policy (Study)

- **Never** write XP per tap (learn awards XP in memory via `awardLearnXp`)
- At summary: `POST /api/session/complete` with aggregated payload
- Offline: queue → `POST /api/session/complete-batch` (flush on bootstrap when authed)

| Piece | Flutter path | Status |
|-------|--------------|--------|
| Grade / subjects / chapters | `study_tab.dart`, widgets | Done |
| Chapter grid + roadmap SVGs | `chapter_grid.dart`, `chapter_roadmap.dart`, `assets/roadmap/` | Done |
| Topic Practice / Learn sheet | `topic_action_sheet.dart` | Done |
| Learning cards | `learn_card_viewer.dart`, `learn_pack_service.dart` | Done |
| Chapter accordion (legacy) | `chapter_accordion.dart` | Kept |
| Pack overlay | `pack_loading_overlay.dart` | Done |
| Practice question | `practice_question.dart` | Done |
| Quiz HUD | `quiz_hud.dart` | Done |
| Summary | `quiz_summary.dart` | Done |
| Question model | `models/question.dart` | Done |
| Pack service | `question_pack_service.dart` | Done (Worker + demo) |
| Session sync to CF | `finishStudySession` → `/api/session/complete` | Done when authenticated |
| Mistake vault library UI | Profile library | Done |
| Stickers / emoji / achievements assets | `assets/stickers/`, `assets/emoji/`, `assets/achievements/`, `assets/images/` | Done |

### Exams catalog (v2)

| Piece | Flutter path | Status |
|-------|--------------|--------|
| `model_exams_structure` v2 parse | `exams_catalog_repository.dart` (`parseExamCatalog`) | Done |
| Grade → section → subject → bundles UI | `exams_tab.dart` | Done |
| Timed exam + review | `exams_tab.dart` session views | Done |

**Last updated:** 2026-09-10

---

## 6. API catalog (TMA `api.js` — Flutter must implement)

Base: `ApiConfig.apiBaseUrl`  
Auth header: `Authorization: Bearer <token>`

| Method | Path | When |
|--------|------|------|
| POST | `/api/auth/telegram` | TMA only |
| POST | `/api/auth/telegram-login` | Flutter Login Widget |
| GET | `/auth/telegram-login` | Hosted Widget page |
| GET | `/api/user/profile` | Bootstrap / refresh |
| POST | `/api/user/update` | Settings |
| POST | `/api/user/onboard` | Onboarding finish |
| DELETE | `/api/user/account` | Account deletion |
| GET | `/api/credits` | After pack charge |
| POST | `/api/session/complete` | Quiz summary |
| POST | `/api/session/complete-batch` | Offline flush |
| GET | `/api/leaderboard` | Rankings |
| POST | `/api/challenge/create` | Community |
| POST | `/api/challenge/join` | Community |
| POST | `/api/challenge/submit` | Battle end |
| GET | `/api/challenge/:id` | Details |
| GET | `/api/challenge/available-count` | Create UI |
| GET | `/api/user/challenge-history` | History |
| GET | `/api/olympiads/active` | Olympiad |
| POST | `/api/olympiad/register` | Register |
| POST | `/api/olympiad/start-ack` | Start |
| POST | `/api/olympiad/submit` | Finish |
| POST | `/api/olympiad/submit-backup` | Offline grace |
| POST | `/api/h2h/pick-ghost` | H2H find rival (ghost + question_ids + botPlan) |
| POST | `/api/h2h/questions-by-ids` | H2H question bodies + credit |
| POST | `/api/h2h/lobby-idle-penalty` | Lobby idle strike |

### Orchestrator

| Path | Purpose |
|------|---------|
| POST `/api/get-pack` | Study unit pack + credit deduct |
| POST `/api/get-bundle` | Bundle by id |
| POST `/api/get-challenge` | Challenge pack |
| POST `/api/get-h2h` | H2H pack |
| POST `/api/grade-challenge` | Worker grade |
| POST `/api/get-olympiad-bundle` | Olympiad |

---

## 7. Write policy (hard rules)

From TMA `writePolicy.js`:

**Batched:** study/exam XP at summary; offline batch; challenge answers local until submit; activity beacon on hide; olympiad one submit.

**Realtime OK:** Worker credit deduct at pack load (H2H duel is local after questions-by-ids).

**Never:** per-tap XP or profile micro-writes for study feedback.

---

## 8. Remaining port order

1. ~~Foundation shell + Study quiz UI~~  
2. ~~Auth client (`flutter_secure_storage`) + 401 kick~~  
3. ~~Study session sync when authenticated~~ + ~~offline pending queue~~  
4. ~~Exams tab (catalog + timed exam + review, Worker `get-bundle` + demo)~~  
5. ~~Community hub (challenges create/join → battle pack, H2H, olympiad hub)~~  
6. ~~Rankings podium + cache + sticky self~~  
7. ~~Onboarding overlay (grade/gender/phone 09+8)~~  
8. ~~Account settings deep form~~  
9. ~~Live H2H / olympiad against existing TMA APIs~~  
10. Visual parity pass side-by-side with TMA  
11. Olympiad crash resume + deep links `match_` / `challengeId_`  
12. Telegram Login Widget + `auth_sessions` on CF Worker — done

---

## 9. Run

```bash
cd "vectorlab_cientside_flutter_app"
flutter pub get
flutter run \
  --dart-define=API_URL=https://vectorlab-backend-cloudflare.vectorlabs-dev.workers.dev \
  --dart-define=WORKER_URL=https://vectorlabs-orchestrator.vectorlabs-dev.workers.dev \
  --dart-define=ALLOW_DEMO_PACKS=true
```

Without Telegram JWT, Study still opens **demo packs** so quiz UI can be exercised end-to-end.

---

## 10. File map (high level)

| TMA | Flutter |
|-----|---------|
| `src/App.jsx` | `features/shell/app_shell.dart` |
| `src/store/useAppStore.js` | `state/app_controller.dart` |
| `src/tabs/StudyTab.jsx` | `features/study/study_tab.dart` |
| `src/components/ChapterGrid.jsx` / `ChapterRoadMap.jsx` | `…/chapter_grid.dart`, `chapter_roadmap.dart` |
| `src/components/LearnCardViewer.jsx` / `TopicActionSheet.jsx` | `…/learn_card_viewer.dart`, `topic_action_sheet.dart` |
| `src/lib/examCatalog.js` / `ExamsTab.jsx` | `data/exams_catalog_repository.dart`, `features/exams/exams_tab.dart` |
| `src/components/QuizHUD.jsx` | `features/study/widgets/quiz_hud.dart` |
| `src/components/questions/PracticeQuestion.jsx` | `…/practice_question.dart` |
| `src/components/ChapterAccordion.jsx` | `…/chapter_accordion.dart` (legacy) |
| `src/lib/questionCdn.js` / `workerBundle.js` / `learnCdn.js` | `data/question_pack_service.dart`, `learn_pack_service.dart` |
| `src/lib/api.js` | `data/api_client.dart` |
| `src/components/OnboardingFlow.jsx` | `features/onboarding/onboarding_flow.dart` |
| `src/components/AccountSettingsView.jsx` | `features/profile/account_settings_view.dart` |
| `src/index.css` tokens | `core/theme/vl_colors.dart` |
