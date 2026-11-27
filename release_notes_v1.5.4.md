# EV Video Stream (CNEVOZ) v1.5.4

### What's New in v1.5.4
- ⚡ **Butter-Smooth UI & 120 FPS High-Refresh Scrolling:** Completely overhauled feed and widget rebuild pipelines across the Home Feed, Library, and Plugin catalog. Replaced bulk provider listeners with targeted `context.select` subscriptions, preventing list-wide redraws during background data refreshes and eliminating scroll micro-stutters.
- 🚀 **Hardware Acceleration & Large Heap Engine:** Enabled application-wide native Android GPU hardware acceleration and `android:largeHeap="true"`. This prevents GC frame drops during 4K/1080p video texture rendering and intensive high-resolution image decoding.
- 📱 **Optimized Split APK Architecture:** Shipped per-ABI split releases (`arm64-v8a`, `armeabi-v7a`, `x86_64`) reducing app download footprint down to ~65MB with faster load times and minimal memory consumption.
- 🛡️ **Native Libmpv / MediaKit R8 Rules:** Added dedicated ProGuard and R8 full-mode keep rules for MediaKit and libmpv video subsystems, guaranteeing rock-solid stability and zero reflection regressions.
- 🎬 **Mydesi Fast-Path Media Engine:** Integrated dedicated high-speed client-side and shielded proxy extraction for Mydesi streams and plugins.
- 🔄 **Seamless v1.5.4 In-App Auto-Update:** Synchronized Cloudflare D1 / Worker release endpoints with direct GitHub CDN binary mirrors for instant one-tap background updating.

