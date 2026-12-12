FROM node:24-bookworm AS ui
WORKDIR /src/web
COPY web/ ./
RUN npm install -g pnpm@11.0.1 \
    && pnpm install --frozen-lockfile \
    && pnpm release

FROM golang:1.27.2-bookworm AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
COPY --from=ui /src/server/frontend/dist ./server/frontend/dist
RUN CGO_ENABLED=0 go build -trimpath \
    -ldflags='-s -w -X github.com/usememos/memos/internal/version.Version=26.11.0' \
    -o /memos ./cmd/memos

FROM debian:bookworm-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && install -d -o 10001 -g 10001 /var/lib/course-app \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /memos /usr/local/bin/memos
COPY course-version /usr/share/course-version
USER 10001:10001
ENTRYPOINT ["/usr/local/bin/memos"]
CMD ["--port", "5230", "--data", "/var/lib/course-app"]
