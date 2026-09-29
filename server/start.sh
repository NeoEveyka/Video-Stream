#!/bin/sh
set -e

echo "=================================================="
echo "🚀 Starting Unified Video Stream Engine on Render"
echo "=================================================="

# 1. Start Python Telegram Streamer on 127.0.0.1:8000 in background
echo "🐍 Starting Telegram Pyrogram Streamer on 127.0.0.1:8000..."
cd /app/tg-streamer
uvicorn main:app --host 127.0.0.1 --port 8000 &
PYTHON_PID=$!

cd /app

# 2. Wait up to 15 seconds for Python service to be responsive
echo "⏳ Waiting for Telegram Streamer to be ready..."
for i in $(seq 1 15); do
    if curl -s http://127.0.0.1:8000/ping > /dev/null 2>&1; then
        echo "✅ Telegram Streamer is ready!"
        break
    fi
    sleep 1
done

# 3. Start Go Master Server in foreground on Render's assigned $PORT
echo "⚡ Starting Go Master Gateway on port ${PORT:-8080}..."
exec ./server-bin
