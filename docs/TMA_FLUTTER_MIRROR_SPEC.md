# VectorLab TMA → Flutter Mirror Spec

> Living document. Source of truth for product behavior:  
> `vectorlab--telegram/client-side code/` (vectorlab-tma).  
> Implementation target: this repo (`vectorlab_cientside_flutter_app`).

**Last updated:** 2026-07-26  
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

**Do not use** legacy `vectorlab-api.duckdns.org` / Hetzner for new work.  
Default Flutter `API_URL` = `https://vectorlab-backend-cloudflare.vectorlabs-dev.workers.dev`.

---

## 3. Authentication & single-session (LOCKED)

### Identity

- Primary key: **`telegram_id`** → D1 `users.uid = telegram_{id}`
- TMA and Flutter map to the **same** user row

### TMA today

1. `window.Telegram.WebApp.initData`
2. `POST /api/auth/telegram` `{ initData }`
3. Worker verifies HMAC (WebApp scheme) → `signUserToken` JWT (30d) — **no session revoke yet**

### Flutter target

1. “Login with Telegram” → Custom Tab / Login Widget hosted page
2. Telegram redirects with `id`, `first_name`, `username`, `auth_date`, `hash`, …
3. `POST /api/auth/telegram-login` (to add) verifies Login Widget HMAC:

```
data_check_string = sorted key=value (exclude hash)
secret_key = SHA256(bot_token)
hash = HMAC-SHA256(data_check_string, secret_key)
```

4. Upsert user by `telegram_id`
5. Create/rotate **`auth_sessions.session_id`** for that user (single active seat)
6. Return JWT with claims `{ uid, sid, user }`
7. Flutter stores JWT in **`flutter_secure_storage`**

### Single-session enforcement

| Event | Behavior |
|-------|----------|
| New login (Flutter or TMA) | Overwrite active `session_id` |
| API call with old JWT `sid` | `401` + `{ error: "session_expired", code: "SESSION_SUPERSEDED" }` |
| Flutter receives 401 superseded | Clear secure storage → login screen: *“Your account was logged in from another device.”* |

### D1 table to add (backend follow-up)

```sql
CREATE TABLE auth_sessions (
  uid TEXT PRIMARY KEY,
  session_id TEXT NOT NULL,
  device_id TEXT,
  created_at TEXT NOT NULL,
  last_seen_at TEXT
);
```

### Play Store testers

- Allowlist tester `telegram_id`s in Worker
- Build-flagged fallback login for reviewers (maps to seeded test user)
- Missing Telegram app: catch launch failure → install / web Login Widget path

See also root `TELEGRAM_AUTH_OPTIONS.md` (superseded lean: Login Widget + custom JWT + single session).

---

## 4. App shell (ported)

| TMA | Flutter | Status |
|-----|---------|--------|
| `App.jsx` header Welcome + streak + wifi | `lib/features/shell/app_shell.dart` | Done |
| `BottomNav.jsx` 5 tabs glass | `vl_bottom_nav.dart` | Done |
| Hide nav on quiz/exam | `hideBottomNav` | Done |
| Toast | `toast_overlay.dart` | Done |
| Login gate (Flutter-only) | `features/auth/login_screen.dart` | Done (UI + launch) |
| Secure session store | `data/session_storage.dart` | Done |
| API client + 401 kick | `data/api_client.dart` | Done (client) |
| CF `auth_sessions` + `/api/auth/telegram-login` | Worker | Done (migrate + deploy; set `TELEGRAM_BOT_USERNAME`) |
| Hosted Login Widget page | `GET /auth/telegram-login` | Done |
| Onboarding overlay | `features/onboarding/onboarding_flow.dart` | Done (ET phone 09+8) |
| Account settings | `features/profile/account_settings_view.dart` | Done |
| Offline session queue | `data/session_pending_queue.dart` | Done |
| Exams `get-bundle` | `question_pack_service.loadExamBundle` | Done (Worker + demo) |
| Challenge lobby → battle pack | Community `_enterArena` | Done (Worker + demo) |
| Live H2H | `head_to_head_hub.dart` | Done (API + demo fallback) |
| Live olympiad exam (no keys) | `olympiad_exam_view.dart` | Done |
| Olympiad crash resume | — | Pending |
| Deep link `match_` / `challengeId_` | — | Pending |
| Visual parity pass vs TMA | — | In progress |

**Tabs:** Study · Community · Rankings · Exams · Profile

**Theme tokens** (`VlColors`): bg `#000000`, secondary `#121214`, card `#1A1A1E`, text `#ECECED`, hint `#707075`, green `#2EE575`, blue `#2481CC`, red `#FF3B30`, orange `#FF9500`, purple `#AF52DE`. Font: Outfit.

---

## 5. Study flow (ported — UI + local/demo packs)

### Navigation

1. Grade carousel → Subject grid (2-col, 132px cards)
2. Chapters accordion → topic tap
3. Pack load overlay → Quiz HUD → Summary ring

### State (mirrors Zustand quiz slice)

`sessionId`, `sessionAnswerLog`, `quizQuestions`, `quizSessionLength`, `quizCurrentIndex`, `quizSelectedOption`, `quizIsLocked`, `quizScore` (+10 correct), `quizCorrectCount` / `Wrong`, `quizTotalTime`, `vault` (max 50)

### Pack loading

- Production: `POST {WORKER_URL}/api/get-pack` with Bearer JWT (+ empty `initData` for Flutter)
- Dev fallback: `ALLOW_DEMO_PACKS=true` (default) loads `assets/data/demo_questions.json` when Worker returns 401/403/503

### Write policy (Study)

- **Never** write XP per tap
- At summary: `POST /api/session/complete` with aggregated payload
- Offline: queue → `POST /api/session/complete-batch` (flush on bootstrap when authed)

| Piece | Flutter path | Status |
|-------|--------------|--------|
| Grade / subjects / chapters | `study_tab.dart`, widgets | Done (visual) |
| Chapter accordion | `chapter_accordion.dart` | Done |
| Pack overlay | `pack_loading_overlay.dart` | Done |
| Practice question | `practice_question.dart` | Done |
| Quiz HUD | `quiz_hud.dart` | Done |
| Summary | `quiz_summary.dart` | Done |
| Question model | `models/question.dart` | Done |
| Pack service | `question_pack_service.dart` | Done (Worker + demo) |
| Session sync to CF | `finishStudySession` → `/api/session/complete` | Done when authenticated |
| Mistake vault library UI | Profile library | Done |

---

## 6. API catalog (TMA `api.js` — Flutter must implement)

Base: `ApiConfig.apiBaseUrl`  
Auth header: `Authorization: Bearer <token>`

| Method | Path | When |
|--------|------|------|
| POST | `/api/auth/telegram` | TMA only |
| POST | `/api/auth/telegram-login` | Flutter (to add) |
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
| POST | `/api/h2h/matchmake` | H2H |
| POST | `/api/h2h/:id/start` | H2H |
| GET | `/api/h2h/:id` | H2H |
| POST | `/api/h2h/:id/answer` | **Realtime exception** |
| POST | `/api/h2h/:id/abandon` | H2H |
| POST | `/api/h2h/lobby-idle-penalty` | Lobby |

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

**Realtime OK:** H2H per-round answer; Worker credit deduct at pack load.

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
9. ~~CF `auth_sessions` + `POST /api/auth/telegram-login` + hosted Login Widget~~ (deploy + `TELEGRAM_BOT_USERNAME`)  
10. ~~Live H2H matchmake/start/answer~~ + ~~olympiad exam without keys~~  
11. Visual parity pass side-by-side with TMA  
12. Olympiad crash resume + deep links `match_` / `challengeId_`  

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
| `src/components/QuizHUD.jsx` | `features/study/widgets/quiz_hud.dart` |
| `src/components/questions/PracticeQuestion.jsx` | `…/practice_question.dart` |
| `src/components/ChapterAccordion.jsx` | `…/chapter_accordion.dart` |
| `src/lib/questionCdn.js` / `workerBundle.js` | `data/question_pack_service.dart` |
| `src/lib/api.js` | `data/api_client.dart` |
| `src/components/OnboardingFlow.jsx` | `features/onboarding/onboarding_flow.dart` |
| `src/components/AccountSettingsView.jsx` | `features/profile/account_settings_view.dart` |
| `src/index.css` tokens | `core/theme/vl_colors.dart` |
