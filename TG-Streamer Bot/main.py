import os
import re
import hmac
import math
import mimetypes
import logging
import asyncio
from typing import Optional, Tuple, Union
from contextlib import asynccontextmanager

# Ensure an event loop exists in main thread for Python 3.12+ / 3.14 before pyrogram import
try:
    asyncio.get_event_loop()
except RuntimeError:
    asyncio.set_event_loop(asyncio.new_event_loop())

from fastapi import Depends, FastAPI, HTTPException, Request, Query, Response
from fastapi.responses import StreamingResponse, JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from pyrogram import Client
from pyrogram.errors import FloodWait, RPCError
from dotenv import load_dotenv

# Load local .env if present
load_dotenv()

# Logging setup
logging.basicConfig(level=logging.INFO, format="%(asctime)s - %(levelname)s - %(message)s")
logger = logging.getLogger("TG-Streamer")

API_ID_RAW = os.environ.get("API_ID", "0").strip()
API_ID = int(API_ID_RAW) if API_ID_RAW.isdigit() else 0
API_HASH = os.environ.get("API_HASH", "").strip()
BOT_TOKEN = os.environ.get("BOT_TOKEN", "").strip()

bot: Optional[Client] = None
bot_init_error: Optional[str] = None
bot_info: Optional[dict] = None


@asynccontextmanager
async def lifespan(app: FastAPI):
    global bot, bot_init_error, bot_info
    if API_ID and API_HASH and BOT_TOKEN:
        logger.info("Initializing Pyrogram Bot Client...")
        try:
            bot = Client(
                "tg_stream_session",
                api_id=API_ID,
                api_hash=API_HASH,
                bot_token=BOT_TOKEN,
                in_memory=True,
                max_concurrent_transmissions=10,
                workers=8,
                no_updates=True,
            )
            await bot.start()
            me = await bot.get_me()
            bot_info = {
                "id": me.id,
                "username": me.username,
                "first_name": me.first_name,
            }
            bot_init_error = None
            logger.info(f"Bot connected successfully as @{me.username} (ID: {me.id}) 🚀")
        except Exception as e:
            bot_init_error = str(e)
            logger.error(f"Failed to start Pyrogram bot: {e}", exc_info=True)
            bot = None
    else:
        bot_init_error = "API_ID, API_HASH, or BOT_TOKEN not set! Set them in Render environment variables or .env file."
        logger.warning(bot_init_error)

    yield

    if bot and getattr(bot, "is_connected", False):
        try:
            await bot.stop()
            logger.info("Pyrogram bot client disconnected cleanly.")
        except Exception as e:
            logger.warning(f"Error during bot shutdown: {e}")


app = FastAPI(
    title="Telegram High-Speed Video Streamer",
    description="Stream Telegram media directly to video players with HTTP Range & seek support.",
    version="1.1.0",
    lifespan=lifespan,
)

# Enable CORS without unsafe wildcard + credentials combination
_raw_origins = os.environ.get("ALLOWED_ORIGINS", "*").strip()
_allowed_origins = [o.strip() for o in _raw_origins.split(",") if o.strip()] or ["*"]
_allow_credentials = "*" not in _allowed_origins

app.add_middleware(
    CORSMiddleware,
    allow_origins=_allowed_origins,
    allow_credentials=_allow_credentials,
    allow_methods=["GET", "HEAD", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Range", "X-TG-Streamer-Secret"],
)


def verify_tg_streamer_auth(request: Request):
    """Enforce shared-secret/bearer header auth between Go gateway and TG-Streamer."""
    expected = os.environ.get("TG_STREAMER_SECRET", "").strip()
    if not expected:
        if os.environ.get("ALLOW_INSECURE_LOCAL_TG_STREAMER", "").strip().lower() == "true":
            return
        raise HTTPException(
            status_code=500,
            detail="Server misconfigured: TG_STREAMER_SECRET is not set.",
        )

    provided = request.headers.get("X-TG-Streamer-Secret", "").strip()
    if not provided:
        auth_header = request.headers.get("Authorization", "").strip()
        if auth_header.startswith("Bearer "):
            provided = auth_header[7:].strip()

    if not provided or not hmac.compare_digest(provided, expected):
        raise HTTPException(status_code=401, detail="Unauthorized")


@app.get("/")
def health_check():
    """Health check endpoint for UptimeRobot monitoring and diagnostics."""
    is_connected = bot is not None and getattr(bot, "is_connected", False)
    return {
        "status": "online",
        "service": "Telegram Video Stream Engine 🚀",
        "bot_connected": is_connected,
        "bot_username": bot_info.get("username") if bot_info else None,
        "bot_error": None if is_connected else bot_init_error,
        "hint": (
            "Ready to stream videos!"
            if is_connected
            else "Ensure API_ID, API_HASH, and BOT_TOKEN are set correctly."
        ),
    }


@app.get("/ping")
def ping():
    return {"ping": "pong", "bot_connected": bot is not None and getattr(bot, "is_connected", False)}


def parse_telegram_url(url: str) -> Tuple[Optional[Union[int, str]], Optional[int]]:
    """
    Parses various Telegram URL formats:
      - https://t.me/c5cel5gl441w/1738
      - https://t.me/channel_name/42/1738 (forum topics)
      - https://t.me/c/1234567890/1738
      - https://t.me/c/1234567890/42/1738 (forum topics)
      - https://t.me/s/channel_name/1738 (web preview)
      - https://telegram.dog/channel_name/1738
      - https://web.telegram.org/a/#-1001234567890_1738
      - https://web.telegram.org/k/#-1001234567890_1738
      - https://web.telegram.org/k/#@channel_1738
      - tg://resolve?domain=channel&post=1738
    Returns (chat_target, message_id)
    """
    cleaned = url.strip().strip("'\"")
    # Strip query parameters (?single, ?comment=123, etc.) and fragments
    cleaned = re.sub(r"[?#].*$", "", cleaned)

    # 1. Web Telegram URLs:
    # web.telegram.org/a/#-1001234567890_1738
    web_match = re.search(r"web\.telegram\.org/[ak]/#(-?\d+)_(\d+)", url, re.IGNORECASE)
    if web_match:
        return int(web_match.group(1)), int(web_match.group(2))

    # web.telegram.org/k/#@channel_1738
    web_user_match = re.search(r"web\.telegram\.org/[ak]/#@([a-zA-Z0-9_]+)_(\d+)", url, re.IGNORECASE)
    if web_user_match:
        return web_user_match.group(1), int(web_user_match.group(2))

    # 2. Deep links: tg://resolve?domain=channel&post=1738
    tg_match = re.search(r"tg://resolve\?domain=([a-zA-Z0-9_]+)&post=(\d+)", url, re.IGNORECASE)
    if tg_match:
        return tg_match.group(1), int(tg_match.group(2))

    # 3. Private channel link: t.me/c/<channel_id>/[topic_id/]<msg_id>
    c_match = re.search(r"(?:t(?:elegram)?\.me|telegram\.dog)/c/(\d+)(?:/\d+)?/(\d+)", cleaned, re.IGNORECASE)
    if c_match:
        raw_id = c_match.group(1)
        chat_id = int(f"-100{raw_id}")
        msg_id = int(c_match.group(2))
        return chat_id, msg_id

    # 4. Public channel link: t.me/[s/]<channel_slug>/[topic_id/]<msg_id>
    pub_match = re.search(r"(?:t(?:elegram)?\.me|telegram\.dog)/(?:s/)?([a-zA-Z0-9_]+)(?:/\d+)?/(\d+)", cleaned, re.IGNORECASE)
    if pub_match:
        channel_slug = pub_match.group(1)
        msg_id = int(pub_match.group(2))
        return channel_slug, msg_id

    return None, None


def get_media_object(message):
    """Extracts streamable video, document, audio, or animation from Pyrogram Message."""
    if not message or getattr(message, "empty", False):
        return None
    return (
        getattr(message, "video", None)
        or getattr(message, "document", None)
        or getattr(message, "animation", None)
        or getattr(message, "audio", None)
        or getattr(message, "video_note", None)
    )


def resolve_mime_type(media, fallback_filename: str = "") -> str:
    """Detects accurate video/audio MIME type for video players."""
    mime = getattr(media, "mime_type", None)
    if mime and mime != "application/octet-stream":
        return mime

    filename = getattr(media, "file_name", None) or fallback_filename
    if filename:
        guessed, _ = mimetypes.guess_type(filename)
        if guessed:
            return guessed

    return "video/mp4"


def parse_byte_range(range_header: str, file_size: int) -> Tuple[int, int, int]:
    """
    Parses HTTP Range header according to RFC 7233.
    Returns (start_byte, end_byte, content_length) or raises ValueError
    """
    if not range_header or not range_header.startswith("bytes="):
        raise ValueError("Invalid Range header format")

    raw_range = range_header[len("bytes="):].strip()
    match = re.fullmatch(r"(\d*)-(\d*)", raw_range)
    if not match:
        raise ValueError("Unparseable range spec")

    start_str, end_str = match.groups()

    if not start_str and not end_str:
        raise ValueError("Empty range")
    elif not start_str:
        # Suffix range: bytes=-500 (last 500 bytes of file)
        suffix = int(end_str)
        if suffix <= 0:
            raise ValueError("Suffix must be positive")
        start_byte = max(0, file_size - suffix)
        end_byte = file_size - 1
    elif not end_str:
        # Prefix range: bytes=1000-
        start_byte = int(start_str)
        end_byte = file_size - 1
    else:
        # Explicit range: bytes=1000-2000
        start_byte = int(start_str)
        end_byte = int(end_str)

    if start_byte >= file_size or start_byte > end_byte or start_byte < 0:
        raise ValueError("Range Not Satisfiable")

    end_byte = min(end_byte, file_size - 1)
    content_length = (end_byte - start_byte) + 1
    return start_byte, end_byte, content_length


def handle_rpc_error(rpc: RPCError) -> HTTPException:
    """Translates Pyrogram RPCError into actionable HTTP error for user."""
    err_str = str(rpc)
    if "CHANNEL_PRIVATE" in err_str or "CHAT_ADMIN_REQUIRED" in err_str or "USER_NOT_PARTICIPANT" in err_str:
        return HTTPException(
            status_code=403,
            detail="Access Denied: The bot is not a member of this channel. Please add your bot to the channel (as Admin if channel is private).",
        )
    elif "USERNAME_NOT_OCCUPIED" in err_str or "USERNAME_INVALID" in err_str:
        return HTTPException(
            status_code=404,
            detail="Telegram channel/username was not found. Please verify the URL.",
        )
    elif "MESSAGE_ID_INVALID" in err_str:
        return HTTPException(
            status_code=404,
            detail="Message not found. It may have been deleted.",
        )
    return HTTPException(
        status_code=400,
        detail=f"Telegram Error ({rpc.__class__.__name__}): {rpc.value or err_str}",
    )


def translate_to_english(text: str) -> str:
    """Translates foreign text (Chinese, Russian, Japanese, etc.) to English using free Google Translate endpoint."""
    if not text or not any(ord(c) > 127 for c in text):
        return text
    try:
        import urllib.request
        import urllib.parse
        import json

        name, ext = text.rsplit('.', 1) if ('.' in text and len(text.rsplit('.', 1)[-1]) <= 4) else (text, '')
        url = f"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=en&dt=t&q={urllib.parse.quote(name)}"
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=3) as resp:
            res = json.loads(resp.read().decode('utf-8'))
            translated = ''.join(chunk[0] for chunk in res[0] if chunk and chunk[0]).strip()
            if translated:
                return f"{translated}.{ext}" if ext else translated
    except Exception as e:
        logger.warning(f"Translation error: {e}")
    return text


def get_media_thumb_obj(media, msg=None):
    """Finds best available thumbnail object from media or message."""
    if not media and not msg:
        return None
    thumbs = getattr(media, "thumbs", None)
    if thumbs and len(thumbs) > 0:
        return thumbs[0]
    thumb = getattr(media, "thumb", None) or getattr(media, "thumbnail", None)
    if thumb:
        return thumb
    if msg and getattr(msg, "photo", None):
        return msg.photo
    return None


@app.get("/extract", dependencies=[Depends(verify_tg_streamer_auth)])
async def extract_media_info(request: Request, url: str = Query(..., description="Telegram post URL")):
    """
    Accepts a Telegram URL (e.g. https://t.me/c5cel5gl441w/1738)
    Returns streamable URL and media metadata.
    """
    if not bot or not getattr(bot, "is_connected", False):
        raise HTTPException(
            status_code=503,
            detail=f"Telegram Bot is not connected. Reason: {bot_init_error or 'Missing credentials'}",
        )

    chat_target, message_id = parse_telegram_url(url)
    if not chat_target or not message_id:
        raise HTTPException(
            status_code=400,
            detail=(
                "Invalid Telegram URL format. Supported examples: "
                "https://t.me/channel_name/1738, "
                "https://t.me/c/1234567890/1738, "
                "https://web.telegram.org/a/#-1001234567890_1738"
            ),
        )

    try:
        # Fetch message from Telegram
        msg = await bot.get_messages(chat_id=chat_target, message_ids=message_id)
        if not msg or getattr(msg, "empty", False):
            raise HTTPException(
                status_code=404,
                detail="Message not found. If this is a private channel, make sure you added the bot as an Administrator!",
            )

        media = get_media_object(msg)
        if not media:
            raise HTTPException(
                status_code=400,
                detail="The specified message does not contain a video, document, or streamable media file.",
            )

        file_name = getattr(media, "file_name", None) or f"Telegram_Video_{message_id}.mp4"
        file_size = getattr(media, "file_size", 0)
        mime_type = resolve_mime_type(media, file_name)
        duration = getattr(media, "duration", 0)

        # Chat ID string for URL safe formatting
        chat_param = str(chat_target)
        stream_url = f"/stream/{chat_param}/{message_id}"
        download_url = f"/download/{chat_param}/{message_id}"

        # Thumbnail URL
        thumb_obj = get_media_thumb_obj(media, msg)
        thumb_url = f"/thumb/{chat_param}/{message_id}" if thumb_obj else None

        # Title / Caption formatting & Auto-English Translation
        caption = getattr(msg, "caption", None)
        title = file_name
        if caption and caption.strip():
            first_line = caption.strip().split("\n")[0].strip()
            if first_line and (file_name.startswith("Telegram_Video_") or not file_name):
                title = first_line

        original_title = title
        title_en = await asyncio.to_thread(translate_to_english, title)

        return {
            "success": True,
            "title": title_en,
            "originalTitle": original_title,
            "fileSize": file_size,
            "fileSizeMb": round(file_size / (1024 * 1024), 2),
            "mimeType": mime_type,
            "duration": duration,
            "thumbnailUrl": thumb_url,
            "streamUrl": stream_url,
            "downloadUrl": download_url,
            "messageId": message_id,
            "chat": chat_param,
        }

    except FloodWait as f:
        raise HTTPException(status_code=429, detail=f"Telegram FloodWait: Wait {f.value} seconds")
    except RPCError as rpc:
        raise handle_rpc_error(rpc)
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error in /extract: {e}", exc_info=True)
        raise HTTPException(status_code=500, detail=str(e))


async def stream_media_generator(client: Client, media, offset_bytes: int, length: int):
    """
    Yields video bytes chunk-by-chunk from Telegram MTProto protocol
    for the exact requested range [offset_bytes, offset_bytes + length - 1].
    """
    CHUNK_SIZE = 1024 * 1024  # 1MB Pyrogram chunk size
    start_chunk = offset_bytes // CHUNK_SIZE
    skip_within_first_chunk = offset_bytes % CHUNK_SIZE
    bytes_remaining = length

    # Calculate exact chunks needed so Pyrogram does not download unnecessary data
    end_chunk = (offset_bytes + length - 1) // CHUNK_SIZE
    chunks_needed = (end_chunk - start_chunk) + 1

    try:
        async for chunk in client.stream_media(media, limit=chunks_needed, offset=start_chunk):
            if not chunk:
                break

            if skip_within_first_chunk > 0:
                if skip_within_first_chunk >= len(chunk):
                    skip_within_first_chunk -= len(chunk)
                    continue
                chunk = chunk[skip_within_first_chunk:]
                skip_within_first_chunk = 0

            if len(chunk) > bytes_remaining:
                yield chunk[:bytes_remaining]
                break
            else:
                yield chunk
                bytes_remaining -= len(chunk)

            if bytes_remaining <= 0:
                break
    except (asyncio.CancelledError, GeneratorExit):
        # Client aborted connection (e.g. user sought forward/backward in player)
        pass


@app.api_route("/stream/{chat_id}/{message_id}", methods=["GET", "HEAD"], dependencies=[Depends(verify_tg_streamer_auth)])
async def stream_media_endpoint(chat_id: str, message_id: int, request: Request):
    """
    Streams video file chunks directly to video players (ExoPlayer, Flutter video_player, browsers).
    Supports HTTP Range requests (206 Partial Content) for seeking forward & backward.
    Supports HTTP HEAD for instant header checks.
    """
    if not bot or not getattr(bot, "is_connected", False):
        raise HTTPException(
            status_code=503,
            detail=f"Telegram Bot not connected: {bot_init_error or 'Missing credentials'}",
        )

    target_chat = (
        int(chat_id)
        if (chat_id.startswith("-100") or chat_id.isdigit() or (chat_id.startswith("-") and chat_id[1:].isdigit()))
        else chat_id
    )

    try:
        msg = await bot.get_messages(chat_id=target_chat, message_ids=message_id)
        if not msg or getattr(msg, "empty", False):
            raise HTTPException(status_code=404, detail="Media message not found or private without bot access")

        media = get_media_object(msg)
        if not media:
            raise HTTPException(status_code=404, detail="Media object not found in message")

        file_name = getattr(media, "file_name", None) or f"Telegram_Video_{message_id}.mp4"
        file_size = getattr(media, "file_size", 0)
        mime_type = resolve_mime_type(media, file_name)

        range_header = request.headers.get("range")
        if range_header:
            try:
                start_byte, end_byte, content_length = parse_byte_range(range_header, file_size)
            except ValueError:
                # 416 Range Not Satisfiable
                return Response(
                    status_code=416,
                    headers={
                        "Content-Range": f"bytes */{file_size}",
                        "Accept-Ranges": "bytes",
                    },
                )

            headers = {
                "Content-Range": f"bytes {start_byte}-{end_byte}/{file_size}",
                "Accept-Ranges": "bytes",
                "Content-Length": str(content_length),
                "Content-Type": mime_type,
                "Cache-Control": "public, max-age=3600",
            }

            if request.method == "HEAD":
                return Response(status_code=206, headers=headers)

            return StreamingResponse(
                stream_media_generator(bot, media, start_byte, content_length),
                status_code=206,
                headers=headers,
            )

        # Full file streaming (if player doesn't send Range header)
        headers = {
            "Accept-Ranges": "bytes",
            "Content-Length": str(file_size),
            "Content-Type": mime_type,
            "Cache-Control": "public, max-age=3600",
        }

        if request.method == "HEAD":
            return Response(status_code=200, headers=headers)

        return StreamingResponse(
            bot.stream_media(media),
            status_code=200,
            headers=headers,
        )

    except FloodWait as f:
        raise HTTPException(status_code=429, detail=f"Telegram FloodWait: Wait {f.value} seconds")
    except RPCError as rpc:
        raise handle_rpc_error(rpc)
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error streaming media ({chat_id}/{message_id}): {e}", exc_info=True)
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/download/{chat_id}/{message_id}", dependencies=[Depends(verify_tg_streamer_auth)])
async def download_media_endpoint(chat_id: str, message_id: int):
    """Direct download link with attachment header."""
    if not bot or not getattr(bot, "is_connected", False):
        raise HTTPException(
            status_code=503,
            detail=f"Telegram Bot not connected: {bot_init_error or 'Missing credentials'}",
        )

    target_chat = (
        int(chat_id)
        if (chat_id.startswith("-100") or chat_id.isdigit() or (chat_id.startswith("-") and chat_id[1:].isdigit()))
        else chat_id
    )

    try:
        msg = await bot.get_messages(chat_id=target_chat, message_ids=message_id)
        if not msg or getattr(msg, "empty", False):
            raise HTTPException(status_code=404, detail="Media message not found")

        media = get_media_object(msg)
        if not media:
            raise HTTPException(status_code=404, detail="Media not found")

        file_name = getattr(media, "file_name", None) or f"Telegram_Video_{message_id}.mp4"
        file_size = getattr(media, "file_size", 0)
        mime_type = resolve_mime_type(media, file_name)

        headers = {
            "Content-Disposition": f'attachment; filename="{file_name}"',
            "Content-Length": str(file_size),
            "Content-Type": mime_type,
        }
        return StreamingResponse(bot.stream_media(media), status_code=200, headers=headers)
    except RPCError as rpc:
        raise handle_rpc_error(rpc)
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Download error: {e}", exc_info=True)
        raise HTTPException(status_code=500, detail=str(e))


_thumb_cache: dict = {}


@app.get("/thumb/{chat_id}/{message_id}", dependencies=[Depends(verify_tg_streamer_auth)])
async def get_thumbnail_endpoint(chat_id: str, message_id: int):
    """
    Returns JPEG thumbnail image of the media directly for video preview cards.
    Cached in-memory so subsequent requests respond in 0ms.
    """
    if not bot or not getattr(bot, "is_connected", False):
        raise HTTPException(
            status_code=503,
            detail=f"Telegram Bot not connected: {bot_init_error or 'Missing credentials'}",
        )

    cache_key = f"{chat_id}_{message_id}"
    if cache_key in _thumb_cache:
        return Response(
            content=_thumb_cache[cache_key],
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=86400"},
        )

    target_chat = (
        int(chat_id)
        if (chat_id.startswith("-100") or chat_id.isdigit() or (chat_id.startswith("-") and chat_id[1:].isdigit()))
        else chat_id
    )

    try:
        msg = await bot.get_messages(chat_id=target_chat, message_ids=message_id)
        if not msg or getattr(msg, "empty", False):
            raise HTTPException(status_code=404, detail="Media message not found")

        media = get_media_object(msg)
        if not media:
            raise HTTPException(status_code=404, detail="Media not found")

        thumb_obj = get_media_thumb_obj(media, msg)
        if not thumb_obj:
            raise HTTPException(status_code=404, detail="No thumbnail available for this media")

        thumb_data = await bot.download_media(thumb_obj, in_memory=True)
        raw_bytes = bytes(thumb_data.getbuffer())

        if len(_thumb_cache) > 200:
            _thumb_cache.pop(next(iter(_thumb_cache)))
        _thumb_cache[cache_key] = raw_bytes

        return Response(
            content=raw_bytes,
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=86400"},
        )
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Thumbnail error: {e}", exc_info=True)
        raise HTTPException(status_code=500, detail=str(e))


if __name__ == "__main__":
    import uvicorn

    port = int(os.environ.get("PORT", 8000))
    print(f"[*] TG-Streamer running locally on http://localhost:{port}")
    uvicorn.run("main:app", host="0.0.0.0", port=port, reload=True)
