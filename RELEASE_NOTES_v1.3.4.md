# CNEVOZ (HeyEV) v1.3.4 — Watch Party Direct Streaming & Re-host, Video Player UI Refinement & Dark Mode Harmony

### 🌟 What's New in v1.3.4

#### 🎬 1. Watch Party Engine & Lobby Overhaul
- **Direct Video URL Input:** Added dedicated video stream URL paste field with instant clipboard paste support (`MP4`, `M3U8`, `HLS`, direct video streams).
- **Auto Title Derivation:** Pasting a raw video URL automatically generates and pre-fills an intuitive party title.
- **Fail-Safe Fast Creation:** Reduced stream extraction timeout to 3 seconds with seamless direct stream fallback, preventing creation timeouts or hung rooms.
- **1-Tap "Re-host / Replay" for Ended Parties:** Past watch parties displayed in "Recent Parties" now feature a 1-tap **Re-host** button that auto-populates all previous video details, thumbnail, duration, and title.
- **Interactive Recent Party Cards:** Tapping anywhere on a recent party card directly opens/joins live parties or immediately initiates a replay.

#### 🎥 2. Clean Video Player Experience
- **Distraction-Free Playback Controls:** Removed Next / Previous episode track buttons from the primary video player overlay per user feedback, leaving a focused Play / Pause, Seek bar, and Skip controls layout.

#### 🌓 3. Dark & Light Theme UI Harmony
- **Refined Dark Theme Styling:** Thoroughly adjusted surface contrast, borders, and text readability across bottom sheets and watch party lobby/room cards.
- **Systematic Light Mode Compatibility:** Preserved crisp contrast and color palettes in both light and dark display modes.

#### 🛡️ 4. View Once & Ephemeral Chat Security
- Preserved strict 1-time view destruction, anti-screenshot (`FLAG_SECURE`) enforcement, continuous 10s/30s countdown timer auto-expiry, and Mojibake character restoration.

---

### 📦 Split APK Assets
- **`HeyEV-v1.3.4-arm64-v8a.apk`** (Recommended for modern Android phones - 64-bit)
- **`HeyEV-v1.3.4-armeabi-v7a.apk`** (For older 32-bit Android phones)
- **`HeyEV-v1.3.4-x86_64.apk`** (For Android emulators & Chromebooks)
