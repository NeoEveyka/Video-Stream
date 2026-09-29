# URL Video Stream — High-Performance Go Backend Engine 🚀

A high-concurrency, ultra-lightweight streaming and URL extraction microservice built in Go.

## Features
- **Zero-Cold-Start Ready**: Instant boot time (<200ms) with minimal memory footprint (~20MB RAM).
- **Site-Specific Fast Extractors**:
  - **TeraBox**: Extraction using `TERABOX_NDUS` session token cookie and API bypass.
  - **Vimeo**: Player config parsing for progressive MP4 and HLS streams.
  - **XVideos / XNXX**: Stream and HLS resolution with ISP bypass flag.
  - **Pornhub**: Master HLS and phncdn direct stream extraction.
  - **Dailymotion**: API metadata extraction.
  - **Spankbang**: Direct mp4 and HLS stream resolution.
  - **MKVFun / DooPlay**: HTML5 embedded player source resolution.
  - **Universal**: Direct HTML5 `<video>`, `<source>`, and `og:video` extraction.
- **In-Memory TTL Cache**: Prevents duplicate scraping across concurrent users.
- **Video Stream Proxy**: Range-aware, chunked HTTP proxy supporting `HEAD` and seekable playback in ExoPlayer.
- **UptimeRobot Health Endpoint**: `/health` keeps free instances (Render/Koyeb) active 24/7.

## Endpoints

| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/health` | Healthcheck for UptimeRobot / monitoring |
| `POST` | `/api/extract` | Extract playable video stream (Body: `{"url":"..."}`) |
| `GET` | `/api/extract?url=...` | Extract playable video stream via query param |
| `GET` | `/api/proxy?url=...` | Stream proxy for ISP/CORS-blocked streams |

## Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| `PORT` | `8080` | Port for the HTTP server |
| `TERABOX_NDUS` | `""` | Optional TeraBox session cookie for high-speed dlink |
| `ALLOWED_ORIGIN` | `*` | Allowed CORS origins |

## Local Development

```bash
# Run locally
go run ./cmd/api/main.go

# Build binary
go build -o server ./cmd/api
```

## Deploying to Render (Free)

1. Create a **New Web Service** on Render connected to this repository.
2. Set Root Directory to `server`.
3. Set Environment to **Go** or **Docker**.
4. Set Build Command: `go build -o server ./cmd/api`
5. Set Start Command: `./server`
6. Add Environment Variable:
   - `TERABOX_NDUS` = your TeraBox `ndus` cookie value.
7. Setup **UptimeRobot** monitor pointing to `https://your-service.onrender.com/health` every 10 minutes to prevent sleep.
