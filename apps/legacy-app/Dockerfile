# syntax=docker/dockerfile:1

# Build stage: a static binary, no C library needed at runtime.
FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
ARG VERSION=dev
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build -trimpath -ldflags "-s -w -X main.version=${VERSION}" -o /out/legacy-app .

# Runtime stage: distroless, so no shell, no package manager and almost
# nothing for a scanner to find. Runs as the built-in non-root user.
FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /out/legacy-app /legacy-app
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/legacy-app"]
