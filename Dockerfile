# One build stage for every Go binary; pick it with --build-arg PKG and the target.
#   docker build --build-arg PKG=./operator/cmd/manager -t operator .
#   docker build --target gitserver --build-arg PKG=./tools/gitserver -t gitserver .
FROM golang:1.27.5-alpine3.24 AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download
COPY . .
ARG PKG
RUN --mount=type=cache,target=/go/pkg/mod --mount=type=cache,target=/root/.cache/go-build \
    CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/app "$PKG"

# go vet and the unit tests (the envtest test skips itself without KUBEBUILDER_ASSETS)
FROM build AS test
RUN --mount=type=cache,target=/go/pkg/mod --mount=type=cache,target=/root/.cache/go-build \
    go vet ./... && go test ./...

FROM alpine:3.24 AS gitserver
RUN apk add --no-cache git git-daemon && adduser -D -u 65532 git && mkdir -p /srv/git && chown git /srv/git
COPY --from=build /out/app /usr/local/bin/gitserver
USER 65532
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/gitserver"]

FROM gcr.io/distroless/static-debian12:nonroot AS runtime
COPY --from=build /out/app /app
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/app"]
