# EV Video Stream v1.5.2

### What's New in v1.5.2
- ☀️ **Light Theme Splash Screen Color Update:** Fixed an issue where the splash screen displayed in black and red colors even when default light theme was active. The splash screen and native window background now adapt to light mode with a clean `#F8FAFC` background, vibrant CNEVOZ brand blue play icon and smooth matching progress bar.
- ⏳ **Offline / Data Off Message Loading Indicator:** Fixed message status when data is off or disconnected. Messages no longer prematurely display a single tick when network is unavailable. Instead, a sleek loading indicator is shown while the message is buffered in the outbox. The moment data/network connects and the message reaches the server, it smoothly transitions to a single tick.
- 🎵 **Zero Background Music Interruptions:** Completely eliminated audio focus stealing on app launch and when sending messages or stickers. Your Spotify, YouTube Music, or background audio continues playing smoothly without pausing.
- ⚡ **Ultra-Smooth Cold & Warm Startup:** Resampled touch inputs to 120Hz/90Hz high-refresh displays, expanded image memory cache to 300MB, eliminated unnecessary video player fallbacks on feed items, and deferred non-critical permission syncs so app opens instantly with zero micro-stutters or frame drops.
- 💬 **Rapid Message & Sticker Fast Sending Fix:** Enhanced the sequential send lock with atomic promise queuing and monotonic microsecond ordering. Rapidly tapping stickers or sending messages in quick succession will never skip, drop, or lose any messages.
- 📸 **Instagram Video & Reels Playback Fix:** Enhanced Instagram post and reel extraction with Cloudflare fallback and responsive web embeds. Optimized Android WebView playback settings so Instagram videos load and play reliably.
- 🎨 **Enhanced Sticker, Emoji & GIF Tray:** Fully refined WhatsApp-style sticker, emoji, and GIF picker panel with quick search, smooth scrolling pagination, custom sticker creation, and favorite shortcuts.

