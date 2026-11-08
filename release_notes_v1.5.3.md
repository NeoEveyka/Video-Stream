# EV Video Stream v1.5.3

### What's New in v1.5.3
- ☀️ **Adaptive Light Theme Splash Screen:** Completely overhauled the splash screen and Android native window launch theme to adapt seamlessly to your active theme. In light theme, the splash screen displays a crisp `#F8FAFC` background with a vibrant CNEVOZ brand blue play icon and loading bar, eliminating all black-and-red flashes.
- ⏳ **Offline / Data Off Real-Time Message Status:** Messages sent while data is turned off or network is offline will no longer falsely show a single tick. Instead, a sleek in-bubble loading indicator is displayed while the message remains safely queued in the outbox. As soon as network connectivity is restored, the message dispatches and automatically transitions to a single tick.
- 🎵 **Uninterrupted Background Music Playback:** Configured non-exclusive ambient audio focus (`AndroidAudioFocus.none` and `mixWithOthers`) and cleaned background media controller initializations so external music from Spotify, YouTube Music, or local players never pauses when launching the app or sending chat messages.
- 💬 **Sequential Zero-Drop Rapid Messaging:** Strengthened the sequential message send lock with promise chaining and microsecond-level monotonic timestamp ordering to guarantee that rapid-fire messages and stickers are never skipped or dropped.
- 📸 **Enhanced Instagram Reels & Post Playback:** Robust regex pattern matching across all Instagram URL formats with responsive web embed fallbacks and gestureless media playback on Android.
- 🔗 **WhatsApp Direct Link Playback & Play Store Redirect Fix:** Fixed an issue where shared video links clicked in WhatsApp redirected to the Google Play Store instead of opening directly in CNEVOZ. Updated Android App Links domain verification certificates in `assetlinks.json`, added fallback directives (`S.browser_fallback_url`) to Chrome intents, and ensured all launcher activity aliases support direct deep-linking.
- 🎨 **Enhanced Sticker, Emoji & GIF Tray:** WhatsApp-style sticker, emoji, and GIF picker panel with fast search, smooth pagination, favorite shortcuts, and custom private sticker creation.

