# 🚀 Telegram Streamer Server Deployment Guide (Render Free Tier)

Yeh guide aapko step-by-step batayegi ki **TG-Streamer Bot** ko Render.com par **100% Free** kaise deploy karein aur kaise UptimeRobot se 24/7 active rakhein.

---

## 📌 Step 1: Telegram Credentials Collect Karein (Sirf 3 Minute)

Aapko sirf 3 values chahiye:

### 1. `API_ID` aur `API_HASH`
1. Apne browser me **[my.telegram.org](https://my.telegram.org)** open karein.
2. Apna Telegram phone number daalein (international format me: e.g. `+91XXXXXXXXXX`).
3. Telegram app me aane wala confirmation code daal kar **Log In** karein.
4. **"API development tools"** par click karein.
5. Form me:
   * **App title:** `StreamerApp`
   * **Short name:** `streamer`
   * Baaki fields blank chhod sakte hain aur **Create application** par click karein.
6. Screen par **`api_id`** (e.g. `24589123`) aur **`api_hash`** (e.g. `7a9b1c...`) dikhega. Dono ko copy karke note kar lein.

### 2. `BOT_TOKEN`
1. Telegram me search karein: **`@BotFather`**
2. `/newbot` send karein.
3. Bot ka Display Name daalein: jaise `My Fast Streamer`
4. Bot ka Username daalein: jaise `my_fast_stream_xbot` (end me `bot` hona chahiye).
5. BotFather aapko ek token dega:
   * Example: `7123456789:AAHq_AbcDEf1234567890`
   * Is **`BOT_TOKEN`** ko copy karein.

---

## 📌 Step 2: Render.com par Deploy Karein (Free)

1. **[Render.com](https://render.com)** par free account banayein (GitHub se login karna sabse best rehta hai).
2. Dashboard me top-right me **`New +`** button dabayein aur **`Web Service`** choose karein.
3. Apna GitHub repository connect karein jisme yeh project hai.
4. Settings page par yeh values fill karein:
   * **Name:** `tg-video-streamer` (ya koi bhi unique name)
   * **Region:** `Singapore` (ya Frankfurt/Oregon)
   * **Root Directory:** `TG-Streamer Bot` ⚠️ *(Dhyan rahe, is folder ka naam exact daalein)*
   * **Runtime:** `Python 3`
   * **Build Command:** `pip install -r requirements.txt`
   * **Start Command:** `uvicorn main:app --host 0.0.0.0 --port $PORT`
   * **Instance Type:** `Free` (0$ / month)

5. **Environment Variables** section me scroll karein aur **Add Environment Variable** par click karke yeh 3 add karein:
   | Key | Value |
   |---|---|
   | `API_ID` | Aapka API ID (e.g. `24589123`) |
   | `API_HASH` | Aapka API Hash |
   | `BOT_TOKEN` | Aapka BotFather Token |

6. Page ke end me **`Create Web Service`** par click kar dein!

🎉 **2 se 3 minute me server live ho jayega.**
Aapko ek live URL milegi jaise:  
`https://tg-video-streamer-xxxx.onrender.com`

---

## 📌 Step 3: Test Kaise Karein?

Browser me yeh URL open karke test karein:

1. **Health Check:**
   `https://tg-video-streamer-xxxx.onrender.com/`
   * Result aana chahiye: `{"status": "online", "bot_connected": true}`

2. **Video Extract Check:**
   `https://tg-video-streamer-xxxx.onrender.com/extract?url=https://t.me/c5cel5gl441w/1738`
   * Result me aapko `streamUrl`, `title`, aur `fileSize` JSON me mil jayega!

---

## 📌 Step 4: Server ko 24/7 Active Rakhna (Never-Sleep Trick)

Render ka free server 15 minute baad so jata hai agar traffic na ho. Isko hamesha chalu rakhne ke liye:

1. **[UptimeRobot.com](https://uptimerobot.com)** par free account banayein.
2. **"Add New Monitor"** par click karein:
   * **Monitor Type:** `HTTP(s)`
   * **Friendly Name:** `TG Streamer KeepAlive`
   * **URL (or IP):** `https://tg-video-streamer-xxxx.onrender.com/ping`
   * **Monitoring Interval:** `Every 5 minutes`
3. **Create Monitor** par click karein.

Ab UptimeRobot har 5 minute me aapke server ko ping karta rahega aur **aapka server 24/7 free me bina soye chalu rahega!** 🚀

---

## 📌 Step 5: Flutter App Me URL Set Karein

Deploy hone ke baad jo live URL mili hai, usko Flutter app me connect karein:

1. File open karein: `lib/utils/constants.dart`
2. `telegramStreamerUrl` me apni deployed Render URL daal dein:
   ```dart
   static String telegramStreamerUrl = "https://tg-video-streamer-xxxx.onrender.com";
   ```
3. Ab aapke app me koi bhi Telegram link daalne par high-speed streaming automatically start ho jayegi!

---

## ⚠️ Common Issues & Troubleshooting

1. **`Access Denied / Chat Admin Required` Error:**
   * Agar channel private hai (`t.me/c/...`), toh apne Telegram bot (`@your_bot_username`) ko us channel me **Admin** banana zaroori hai, taaki bot video messages read kar sake.
2. **`bot_connected: false` in Health Check:**
   * Render Dashboard me jaakar Environment Variables check karein (`API_ID`, `API_HASH`, `BOT_TOKEN`) me koi extra space ya typo na ho.
3. **Local Machine par Run Karna:**
   * `TG-Streamer Bot` folder me ek `.env` file banayein (`.env.example` dekh kar).
   * Terminal me command run karein: `python main.py`

