### 🚀 HeyEV v1.2.7 Official Release

#### 🌟 What's New in v1.2.7:
- 💬 **Bi-Directional Gesture Swiper & Message Info System**:
  - **Swipe Right to Reply**: Physics-based rubber-band spring resistance (`Curves.easeOutCubic`) with glowing animated curved reply icon & medium haptic feedback.
  - **Swipe Left for Message Info & Seen Timestamps**: Smoothly reveals detailed delivery timeline:
    - 👁️ **Read / Seen**: Exact date, time & second (`EEE, d MMM yyyy • h:mm:ss a`) + Double Orange Tick.
    - 📥 **Delivered**: Sub-second delivery timestamp + Double Checkmark.
    - 📤 **Sent**: Message sent timestamp + Single Checkmark.
    - 🔒 **End-to-End Encryption (E2EE)**: 256-bit AES-GCM verification & quick-copy message utilities.
  - Quick **"Info"** action added to the long-press reaction bar.
- ⚡ **Direct Chat Engine & Ticks Optimization**:
  - Zero-latency message sent, delivered, and read status acknowledgments across WebSocket & Cloudflare D1.
  - Persistent timestamp tracking for message delivery and seen receipts.
  - Smooth high-performance UI with zero layout shifts.

#### 📦 Download Links:
- **app-arm64-v8a-release.apk** (Recommended for 95% of modern Android devices)
- **app-armeabi-v7a-release.apk** (For older 32-bit Android devices)
- **app-x86_64-release.apk** (For x86_64 Tablets / Emulators)
