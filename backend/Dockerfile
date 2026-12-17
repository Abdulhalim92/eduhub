# Один образ на три бинарника (api, worker, seed): сервис выбирается командой в docker-compose.
FROM golang:1.26-alpine AS builder

WORKDIR /build

# Зависимости кешируются отдельно от кода
COPY go.mod go.sum ./
RUN go mod download

COPY . .

RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/api ./cmd/api \
 && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/worker ./cmd/worker \
 && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/seed ./cmd/seed

# Финальный образ без shell и пакетного менеджера, не root (uid 65532)
FROM gcr.io/distroless/static-debian12:nonroot

COPY --from=builder /out/ /app/

USER nonroot:nonroot
EXPOSE 8080
ENTRYPOINT ["/app/api"]
