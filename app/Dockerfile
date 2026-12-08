# syntax=docker/dockerfile:1

FROM golang:1.27-alpine AS builder
WORKDIR /src

COPY go.mod ./
COPY main.go ./

RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build -trimpath -ldflags="-s -w" -o /out/server ./main.go

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=builder /out/server /server

USER 10001:10001
EXPOSE 8080

ENTRYPOINT ["/server"]
