# Telegram Authentication Options — VectorLab Flutter Client

Decision log for how the **Flutter app** proves Telegram ownership, binds accounts, and stays aligned with the **Telegram Mini App (TMA)**.  
We keep multiple options documented here; **final choice TBD**.

Related product decisions already leaning in:

- Key on **`telegram_id`** (immutable), never username alone.
- Telegram handshake primarily when **installing / unauthenticated** (or rebinding), not every cold start.
- Prefer **one active device/session** per paid seat: a new successful bind/login **revokes** the previous session.
- Do **not** modify the TMA repo for this — Flutter + shared backend only.

---

## Goals

| Goal | Why |
|------|-----|
| Prove the user owns a Telegram account | Anti–casual account sharing for paid seats |
| Same identity across Flutter + TMA | One `telegram_id` → one DB user |
| Low daily friction | Bind once; then local JWT / secure session |
| Single-device (or single-session) enforcement | New device completes handshake → old session ends |
| Play Store–safe | Reviewer access, privacy, account deletion |

---

## Option A — Deep-link bot bind + realtime confirm (Firebase)

**Idea:** Flutter opens the bot with a short-lived token; bot writes `telegramId` to the user document; Flutter listens (e.g. Firestore) until connected.

### Flow

1. **Flutter — “Connect Telegram”**  
   Backend creates a secure, short-lived linking token bound to the current app user.  
   Open Telegram via `url_launcher`:

   ```dart
   import 'package:url_launcher/url_launcher.dart';

   Future<void> openTelegramBot(String uniqueToken) async {
     final url = Uri.parse(
       'https://t.me/YourBotUsername?start=link_$uniqueToken',
     );
     if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
       throw Exception('Could not launch Telegram');
     }
   }
   ```

2. **Bot server — `/start link_<token>`**  
   - Parse token + `msg.from.id` (`telegram_id`).  
   - Look up which account issued that token.  
   - Permanently bind `telegram_id` on the user profile (Firestore/DB).

3. **Flutter — wait for completion**  
   Show “Waiting for Telegram verification…”.  
   Listen to the user document; when `telegramId` appears → “Connected!” → enter main shell.

### Pros

- Fast UX once Firestore (or equivalent) updates.  
- No password sharing for the Telegram bind step.  
- Clean path to TMA: later `initData` matches the same `telegram_id`.

### Cons

- Ties auth/session UX to Firebase (cost, lock-in, another moving part).  
- Our stack today is closer to **Hetzner VPS + JWT** than Firestore-first.

### Security notes

- Tokens: short TTL (e.g. ~5 minutes), one-time use.  
- Store bind against **`telegram_id`**, not `@username`.

---

## Option B — Same bot bind, **no Firebase** (custom backend + JWT) ✅ preferred lean

**Idea:** Identical product flow as A, but session and wait-loop use **our API** (JWT, Postgres/SQLite/etc.), matching VectorLab’s existing VPS orientation.

### Flow

1. **Flutter register / soft login (optional first step)**  
   Email/password, phone OTP, username+PIN, or “start as guest then bind Telegram”.  
   Backend issues a **JWT**; Flutter stores it in `flutter_secure_storage`.

2. **Request Telegram link**  
   Authenticated Flutter calls backend → temporary linking token (e.g. 5 minutes) tied to `user_id`.

3. **Deep link to bot**  
   `t.me/YourBot?start=link_<token>` (external Telegram app).

4. **Bot captures Telegram ID**  
   On `/start link_<token>`: extract `telegram_id`, attach to that `user_id`, invalidate token.

5. **Session sync back to Flutter**  
   While waiting, Flutter **polls**, or uses **WebSocket / SSE**, until profile shows `telegram_id` bound (and optionally a refreshed JWT with claims).

6. **One device / one session**  
   On successful bind or login on device B:  
   - Create new device session id.  
   - **Revoke** previous session(s).  
   - Device A next API call → `401` / “Signed in elsewhere” → must complete Telegram launch again to reclaim the seat.

### Pros

- Fits current VectorLab backend (API JWT, no Firebase required).  
- Same TMA story: validate `initData` → lookup `telegram_id` → issue JWT.  
- Full control over session revoke / device caps.

### Cons

- Must implement wait channel (poll/WS) ourselves.  
- Bot + API must share the same user/session store carefully.

### TMA login (shared with Option A once `telegram_id` exists)

1. TMA reads Telegram WebApp `initData`.  
2. Sends `initData` to backend.  
3. Backend verifies HMAC with **bot token**.  
4. Extracts `telegram_id` → find user → return JWT.  
   No password screen inside Telegram.

---

## Option C — Bot button launches Flutter via **App Links** (re-auth / new device)

**Idea:** After install or when unauthenticated, user opens the bot; bot shows an **inline button** (not a raw pasted URL in message text) whose `url` is an **App Link / Universal Link**, e.g. `https://app.vectorlab…/auth?token=…`, which opens the Flutter app and completes auth.

### When to use

- First install / cleared storage / revoked session.  
- Taking over a seat from another device (old session completed/revoked).

### Pros

- Matches “launch from Telegram button” UX without daily friction.  
- One-time token on the button limits casual link forwarding if TTL is short.

### Cons

- Requires correct Android App Links + iOS Universal Links setup.  
- Telegram still opens a URL under the hood (button ≠ magic native APK launch).  
- Play reviewers need a bypass (see below).

### Relationship to A/B

- C is a **delivery UX** for the linking/re-auth token.  
- A or B is the **backend identity + session** model.  
- Typical combo: **B + C**.

---

## Option D — Phone OTP / email primary; Telegram optional bind

**Idea:** Primary login is phone or email. “Connect Telegram” is optional (or required only for paid).

### Pros

- Familiar Play Store pattern; easier reviewer test accounts.  
- Works if Telegram is blocked/unavailable.

### Cons

- Weaker anti-sharing unless Telegram is later required for paid.  
- Two identity systems to merge carefully.

---

## Option E — Telegram Login Widget / OAuth-style (web-oriented)

**Idea:** Use Telegram’s Login Widget or similar web flows; less natural for a pure native Flutter first-run.

### Pros

- Official Telegram login surface.

### Cons

- Awkward inside a native mobile shell vs bot deep-link.  
- Still need `telegram_id` bind + our JWT.

---

## Comparison (quick)

| Option | Firebase? | Fits our VPS? | Anti-share | Flutter UX | TMA ready |
|--------|-----------|---------------|------------|------------|-----------|
| A — Bot + Firestore listen | Yes | Weak fit | Good if + session revoke | Good | Yes |
| B — Bot + custom JWT | No | Strong | Strong with 1-session | Good | Yes |
| C — App Link button from bot | Either | Yes | Strong for re-auth | Best for “launch from chat” | N/A (Flutter) |
| D — Phone/email first | Optional | Yes | Needs extra rules | Easiest review | Bind later |
| E — Login Widget | No | Possible | Medium | Awkward native | Partial |

**Current lean (not final):** **B + C**, with **one active session per `telegram_id`**, Telegram only when unauthenticated or reclaiming a device.

---

## Session model (shared recommendation)

```
User
  telegram_id        # permanent bind after handshake
  ...profile fields

DeviceSession
  session_id
  user_id
  device_fingerprint / install_id
  refresh_token_hash
  created_at / last_seen
  revoked_at
```

Rules:

1. Authenticated API calls require a **non-revoked** session.  
2. Completing Telegram auth on a new device **revokes** prior sessions.  
3. Old app shows a clear “Session moved — reconnect via Telegram” screen.  
4. Linking tokens: **single-use**, short TTL, bound to intended `user_id` (or anonymous pending row).

---

## Google Play — does Telegram-ID auth work?

**Yes**, if policies are met. Google does not require Google Sign-In; it requires access, privacy, and account controls.

### 1. Test account / App Access for reviewers

Telegram-only login is hard for reviewers (they may not complete a real bot handshake).

Provide in Play Console **App Access**:

- Step-by-step instructions, **and/or**  
- A **reviewer bypass**: fixed test JWT, magic deep link, or staging bot token documented for Google.

Without this, review can stall or reject for “can’t access app.”

### 2. Privacy Policy + Data Safety

Collecting `telegram_id` is a personal identifier:

- In-app + store listing Privacy Policy must say we collect Telegram IDs for account/session.  
- Data Safety form: declare identifiers, purpose, encryption, sharing (if any).

### 3. In-app account deletion

If users can create an account, Play requires **easy deletion** in-app **and** an external web path.  
Deletion must wipe or unlink `telegram_id` and related personal data per policy.

---

## Open decisions (decide later)

- [ ] Primary path: **B+C** vs phone-first **D** then Telegram for paid  
- [ ] Soft account before Telegram vs Telegram-creates-account  
- [ ] Hard **1 device** vs allow N sessions (e.g. phone + tablet)  
- [ ] Wait channel: poll vs WebSocket/SSE  
- [ ] Bot username / production deep-link domain for App Links  
- [ ] Reviewer bypass design for Play  
- [ ] Whether paid tier **requires** Telegram bind always  

---

## Out of scope for this doc

- Implementation tickets / exact API schemas (add when we pick an option).  
- Changes to `vectorlab--telegram` TMA client (read-only reference; shared backend only).

---

## Sources / notes folded in

- Flutter → `t.me/Bot?start=link_<token>` via `url_launcher`.  
- Bot binds `telegram_id` from `/start` payload.  
- Completion via Firestore stream **or** custom poll/WS + JWT (no Firebase required).  
- TMA: validate `initData` → same `telegram_id` → JWT.  
- Play: App Access, Privacy/Data Safety, account deletion.
