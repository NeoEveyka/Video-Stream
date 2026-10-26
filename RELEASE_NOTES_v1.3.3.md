# CNEVOZ (HeyEV) v1.3.3 — View Once Privacy Security, Timed Media Auto-Destruct & Anti-Screenshot Shield

### 🌟 What's New in v1.3.3

#### 🛡️ 1. Complete View Once & Timed Media Security (WhatsApp / Telegram Grade)
- **Sender Protection:** Senders can no longer reopen their own View Once or Timed media bubbles. Tapping alerts that view-once media can only be opened by the recipient.
- **Strict 1-Time View Destruction:** Media can be viewed strictly once. As soon as the recipient opens and closes or navigates back, the photo/video is consumed immediately and securely purged from memory and cache.
- **Continuous Countdown Timers (10s / 30s):** Timers initiate immediately upon display and persist without pause even if navigated back—instantly expiring and disappearing upon completion.
- **Hardware Screenshot & Screen Recording Prevention (`FLAG_SECURE`):** Native Android window security flags dynamically engage upon opening ephemeral media to block screenshots ("Can't take screenshot due to security policy") and black out screen recordings.
- **Export & Storage Blocking:** Disabled gallery downloading, image editing, and link sharing on ephemeral media to prevent media extraction.

#### 🎨 2. Chat UI & Mojibake Encoding Restoration
- **Encoding Bug Fixed:** Resolved UTF-8 decoding glitches (Mojibake `ðŸ”· Photo` string corruption) across cached files and models.
- **Cleaner Photo Message Bubbles:** Resilient placeholder checks prevent default camera tags from inadvertently displaying as visible caption text below image previews.

#### 📱 3. System & Build Optimization
- App version updated to **`1.3.3+25`**.
- Split per-ABI release APK binaries built for `arm64-v8a`, `armeabi-v7a`, and `x86_64`.

---

### 📦 Split APK Assets
- **`HeyEV-v1.3.3-arm64-v8a.apk`** (Recommended for modern Android phones - 64-bit)
- **`HeyEV-v1.3.3-armeabi-v7a.apk`** (For older 32-bit Android phones)
- **`HeyEV-v1.3.3-x86_64.apk`** (For Android emulators & Chromebooks)
