# ----------------------------------------------------
# Stage 1: Build Statically Linked Go Binary
# ----------------------------------------------------
FROM golang:1.23-alpine AS go-builder

WORKDIR /app

# Cache Go module dependencies
COPY go.mod go.sum ./
RUN go mod download

# Copy source code and build optimized binary
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-w -s" -o server-bin ./cmd/api

# ----------------------------------------------------
# Stage 2: Python Runtime + TG-Streamer + Go Gateway
# ----------------------------------------------------
FROM python:3.10-slim

WORKDIR /app

# Install system build dependencies for tgcrypto + curl for internal healthcheck
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    g++ \
    libssl-dev \
    curl \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Install Python requirements
COPY tg-streamer/requirements.txt ./tg-streamer/
RUN pip install --no-cache-dir -r ./tg-streamer/requirements.txt

# Copy Go binary from builder
COPY --from=go-builder /app/server-bin ./server-bin

# Copy Python TG-Streamer source files
COPY tg-streamer/ ./tg-streamer/

# Copy entrypoint script and ensure Unix line endings
COPY start.sh ./start.sh
RUN sed -i 's/\r$//' ./start.sh && chmod +x ./start.sh

# Environment settings
ENV PORT=8080
ENV TG_STREAMER_URL=http://127.0.0.1:8000

EXPOSE 8080

CMD ["./start.sh"]
