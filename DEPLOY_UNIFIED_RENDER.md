# 🚀 Unified Server Deployment Guide (Go + Telegram Streamer on Render)

Yeh guide aapko batayegi ki **Go Extraction Server** aur **Telegram Streamer Bot** dono ko **Render.com par sirf 1 Free Web Service** me kaise deploy karein.

---

## 🌟 Kya Badla Hai?
* **Pehle:** 2 alag-alag servers (Go alag, Python TG-Streamer alag).
* **Ab:** **1 Single Container** jo dono ko ek sath chalata hai.
  * Go Engine Render ke public port par master gateway banta hai.
  * Telegram Streamer container ke andar background me chal kar range requests serve karta hai.
  * RAM usage sirf ~110 MB (Render ki 512 MB limit se bohot kam).

---

## 📌 Step 1: Render.com par New Web Service Banayein

1. **[Render.com Dashboard](https://dashboard.render.com)** open karein.
2. Top-right me **`New +`** button par click karein aur **`Web Service`** select karein.
3. Apna GitHub repository connect karein (`URL-Video-Stream-main`).
4. Settings page par yeh values bharein:
   * **Name:** `url-video-stream-unified` (ya koi bhi naam)
   * **Region:** `Singapore` (ya Frankfurt)
   * **Root Directory:** `server` ⚠️ *(Bohat zaroori: ise `server` set karein)*
   * **Runtime / Environment:** **`Docker`**
   * **Instance Type:** **`Free`** ($0 / month)

---

## 📌 Step 2: Environment Variables Add Karein

Neeche scroll karke **Environment Variables** section me yeh keys add karein:

| Key | Example Value | Kaha se milega? |
|---|---|---|
| `API_ID` | `37578607` | [my.telegram.org](https://my.telegram.org) -> API development tools |
| `API_HASH` | `597e64aac79ec63c7b6497b27f1f8d73` | [my.telegram.org](https://my.telegram.org) |
| `BOT_TOKEN` | `8940654709:AAEr06up...` | Telegram me **@BotFather** se |
| `TERABOX_NDUS` *(Optional)* | `YXXXXX...` | TeraBox account cookie (high-speed download ke liye) |
| `ALLOWED_ORIGIN` *(Optional)* | `*` | CORS ke liye |

End me **`Create Web Service`** par click kar dein!

🎉 **3 se 4 minute me Docker image build hokar live ho jayegi.**
Aapko ek live URL milegi jaise:
`https://url-video-stream-unified.onrender.com`

---

## 📌 Step 3: Server Test Kaise Karein?

Browser me yeh URLs open karke check karein:

1. **Dual-Engine Health Check:**
   `https://your-service.onrender.com/health`
   * Result:
     ```json
     {
       "status": "ok",
       "service": "Unified Video Streaming & Extraction Engine 🚀",
       "go_engine": "online",
       "telegram_engine": {
         "online": true,
         "details": { "ping": "pong", "bot_connected": true }
       }
     }
     ```

2. **Root Endpoint:**
   `https://your-service.onrender.com/`
   * Result:
     ```json
     {
       "message": "Unified Video Stream Engine (Go + Telegram Pyrogram) is Live 🚀",
       "version": "3.0.0",
       "go_engine": true,
       "telegram_streamer": true
     }
     ```

3. **Telegram Extraction (Unified `/api/extract`):**
   ```bash
   https://your-service.onrender.com/api/extract?url=https://t.me/c5cel5gl441w/1738
   ```
   * Result me direct `playable_url` mil jayega!

---

## 📌 Step 4: Flutter App me Sirf Ek URL Set Karein

File open karein: `lib/utils/constants.dart`

Ab aapko 2 alag URLs rakhne ki zaroorat nahi hai. Dono jagah apni nayi single Render URL daal dein:

```dart
// Cloud Serverless API Endpoints
static const String renderBackendUrl =
    "https://url-video-stream-unified.onrender.com";

// Telegram Streamer URL (ab dono SAME hain!)
static String telegramStreamerUrl =
    "https://url-video-stream-unified.onrender.com";
```

---

## 📌 Step 5: UptimeRobot se 24/7 Active Rakhna (Free Trick)

Render ka free server 15 minute bina traffic ke sleep me chala jata hai. Isko 24/7 active rakhne ke liye:

1. **[UptimeRobot.com](https://uptimerobot.com)** par free account banayein.
2. **Add New Monitor**:
   * **Type:** `HTTP(s)`
   * **Name:** `Unified Streamer KeepAlive`
   * **URL:** `https://your-service.onrender.com/health`
   * **Interval:** `Every 5 minutes`
3. Save karein!

Ab sirf is **ek monitor** se Go engine aur Telegram Bot dono 24/7 active rahenge! 🚀
