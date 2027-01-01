# Gatus 5.38.0 with updated dependencies and an Online/Offline label for reported game status.
# The official image had known High findings when this was prepared. Origin, checksums and how to move on: README.md.
# Every input is pinned: the source by commit, the base images by digest, all modules by go.sum and package-lock.json.
FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS source
ADD https://github.com/TwiN/gatus.git#d255d0cd4d69ce818574cfdb3a7e82407e6559d7 /src
WORKDIR /src
COPY patches/ patched.sha256 /patches/
RUN apk add --no-cache patch \
    && patch -p1 --fuzz=0 < /patches/dependencies.patch \
    && patch -p1 --fuzz=0 < /patches/game-status-label.patch \
    && sha256sum -c /patches/patched.sha256

FROM node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400 AS frontend
COPY --from=source /src/web /src/web
WORKDIR /src/web/app
RUN npm ci --ignore-scripts --no-audit --no-fund && npm run build

FROM source AS build
ENV GOTOOLCHAIN=local GOSUMDB=sum.golang.org CGO_ENABLED=0 GOOS=linux
RUN rm -rf web/static/css web/static/js
COPY --from=frontend /src/web/static/ web/static/
RUN go mod verify && go build -mod=readonly -trimpath -buildvcs=false -ldflags="-s -w" -o /out/gatus .
# The build is reproducible: another result means other contents. Recorded for amd64, the only platform tested.
RUN [ "$(go env GOARCH)" != amd64 ] \
    || echo '4183cd842e5872befe0a8640878b9378227d5e6b9b99efbba8909afd98a23705  /out/gatus' | sha256sum -c -
# /data needs its owner in the image; the other directories only have to be readable for the runtime user.
RUN install -d -m 0755 /rootfs/etc/ssl/certs /rootfs/config \
    && install -d -m 0700 -o 65532 -g 65532 /rootfs/data \
    && install -m 0555 /out/gatus /rootfs/gatus \
    && install -m 0444 /etc/ssl/certs/ca-certificates.crt /rootfs/etc/ssl/certs/ca-certificates.crt

FROM scratch
LABEL org.opencontainers.image.title="Gatus (patched dependencies)" \
      org.opencontainers.image.source="https://github.com/TwiN/gatus" \
      org.opencontainers.image.revision="d255d0cd4d69ce818574cfdb3a7e82407e6559d7" \
      org.opencontainers.image.version="5.38.0-patched" \
      org.opencontainers.image.licenses="Apache-2.0" \
      smithers.panel.internal="true"
COPY --from=build /rootfs/ /
COPY LICENSE THIRD-PARTY.md /licenses/gatus/
USER 65532:65532
ENV GATUS_CONFIG_PATH=/config/config.yaml GATUS_LOG_LEVEL=WARN PORT=8080
EXPOSE 8080
ENTRYPOINT ["/gatus"]
