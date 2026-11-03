## What's New in v1.4.5 🚀

### 🎨 Structured Home Search & Systematic Grid Layout
* **Proportional Cinema Poster Cards**: Standardized card aspect ratios (`0.58` mobile, `0.62` desktop) eliminating vertical stretching, misaligned heights, and irregular gaps.
* **Sharp, Full-Bleed Posters**: Removed blurry background wings/halo margins by switching to clean `BoxFit.cover`, giving all movie & series posters a crisp, cinema-grade look.
* **Uniform 2-Line Title Container**: Standardized 32px container with intelligent multi-line ellipsis so titles across adjacent grid columns align evenly.
* **Compact Action Button Cluster**: Optimized bookmark and modern share buttons into sleek 26x26 circular action pills, freeing up over 20% horizontal space and preventing text overlap.
* **Intelligent Search Header Layout**: Completely redesigned search result headers with `Expanded` title support, dynamic badge counts (e.g. `3 matches found`), and one-tap "Open Explorer >" button without any text truncation.
* **Seamless Shimmer Skeletons**: Matched loading skeleton cards to the exact new dimensions for zero layout shifts during fast queries.

---

### 🔥 Refined HotPic Explorer & Fluid Touch Gestures
* **Streamlined Header**: Removed the redundant top-left back button for a cleaner, modern top bar.
* **Structured 38x38 Action Buttons**: Unified the search toggle and refresh trigger into symmetrical glassmorphic buttons with subtle glowing accents.
* **360° Silky Refresh Animation**: Added continuous physics-based rotation (`AnimatedRotation`) on refresh triggers for immediate visual feedback.
* **Tactile Spring Feedback**: Added `AnimatedPressable` micro-spring compression (`scaleFactor: 0.96`) across all media cards, album tiles, and creator collections.

---

### ⚡ Video Playback & Stream Engine Optimizations
* **Instant Seek & Scrubbing**: Enhanced video player timeline seeking with minimized pre-buffering latency on HLS and direct MP4/MKV streams.
* **Hardware-Accelerated 60/120 FPS Rendering**: Smooth, buttery scrolling and media playback across high refresh rate OLED and AMOLED displays.
* **Stream Relay Stability**: Hardened Cloudflare & Go relay pipelines with persistent HTTP/2 keep-alive sockets to prevent random playback dropouts.
* **Sub-50ms Navigation Caching**: Zero-delay instant transitions between feed results, media info, and player stages.

---

### 📦 Direct Downloads & In-App Update
This update is fully integrated into the in-app auto-updater. You can update directly from inside the app or download the APK below:

* **Recommended for 99% of Android Phones**: [**CNEVOZ-v1.4.5.apk**](https://github.com/NeoEveyka/EV-Public/releases/download/v1.4.5/CNEVOZ-v1.4.5.apk) (`app-arm64-v8a-release.apk`)
* **Legacy 32-bit Devices**: [**app-armeabi-v7a-release.apk**](https://github.com/NeoEveyka/EV-Public/releases/download/v1.4.5/app-armeabi-v7a-release.apk)
* **Emulators & ChromeOS**: [**app-x86_64-release.apk**](https://github.com/NeoEveyka/EV-Public/releases/download/v1.4.5/app-x86_64-release.apk)

