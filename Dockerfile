# syntax=docker/dockerfile:1
# Copyright (C) 2026 sognix
# SPDX-License-Identifier: AGPL-3.0-or-later

FROM ghcr.io/linuxserver/baseimage-selkies:ubuntunoble

# set version label
ARG BUILD_DATE
ARG VERSION
# Video2X release the image is built with. Pinned on purpose: Renovate (renovate.json)
# opens a pull request for a new upstream release, so CI tests it before it lands.
# CI reads this line; a manual workflow run or --build-arg can override it.
ARG VIDEO2X_VERSION=6.4.0
LABEL build_version="Linuxserver.io-style version:- ${VERSION} Build-date:- ${BUILD_DATE}"
LABEL maintainer="sognix"
LABEL project="video2x-webGUI"
LABEL video2x.version="${VIDEO2X_VERSION}"

RUN \
  echo "**** install ffmpeg/ffprobe (preview clips, video info) ****" && \
  apt-get update && \
  apt-get install -y --no-install-recommends ffmpeg && \
  echo "**** install video2x ****" && \
  mkdir -p /tmp/video2x && \
  curl -o \
    /tmp/video2x/Video2X.AppImage -L \
    "https://github.com/k4yt3x/video2x/releases/download/${VIDEO2X_VERSION}/Video2X-x86_64.AppImage" && \
  chmod +x /tmp/video2x/Video2X.AppImage && \
  cd /tmp/video2x && \
  ./Video2X.AppImage --appimage-extract && \
  rm -rf squashfs-root/usr/share/doc squashfs-root/usr/share/man && \
  cp -a squashfs-root/usr/. /usr/ && \
  ldconfig && \
  echo "**** disable unused desktop-streaming services ****" && \
  rm -f \
    /etc/s6-overlay/s6-rc.d/user/contents.d/svc-selkies \
    /etc/s6-overlay/s6-rc.d/user/contents.d/svc-xorg \
    /etc/s6-overlay/s6-rc.d/user/contents.d/svc-de \
    /etc/s6-overlay/s6-rc.d/user/contents.d/svc-pulseaudio \
    /etc/s6-overlay/s6-rc.d/user/contents.d/svc-xsettingsd \
    /etc/s6-overlay/s6-rc.d/user/contents.d/svc-dbus \
    /etc/s6-overlay/s6-rc.d/user/contents.d/svc-docker && \
  echo "**** cleanup ****" && \
  rm -rf \
    /tmp/video2x \
    /var/lib/apt/lists/* \
    /tmp/*

# Real-ESRGAN general v3 weights (realesr-generalv3, -wdn): in the Video2X repository
# since commit afa37f9, but in no Video2X release yet (6.4.0 doesn't accept the name).
# Each goes into its own folder under the file name of realesr-animevideov3, which
# Video2X does accept; jobs with these models run in that folder, where Video2X looks
# for model files first (catalog.py, "realesr-generalv3"). Pinned to a commit and
# checked by hash. Drop this once a Video2X release ships the models itself.
ARG VIDEO2X_MODELS_COMMIT=7db9c18d6278bbad9c3eda0e4e4ae210f9a688eb
RUN \
  echo "**** add realesr-generalv3 models ****" && \
  base="https://raw.githubusercontent.com/k4yt3x/video2x/${VIDEO2X_MODELS_COMMIT}/models/realesrgan" && \
  for model in realesr-generalv3 realesr-generalv3-wdn; do \
    dir="/app/models/${model}/models/realesrgan" && \
    mkdir -p "${dir}" && \
    curl -fsSL -o "${dir}/realesr-animevideov3-x4.param" "${base}/${model}-x4.param" && \
    curl -fsSL -o "${dir}/realesr-animevideov3-x4.bin" "${base}/${model}-x4.bin" || exit 1; \
  done && \
  printf '%s  %s\n' \
    c39f063276971559c79dfdcb2586430191d5c1e7cd005f35a50e6305f74560a0 /app/models/realesr-generalv3/models/realesrgan/realesr-animevideov3-x4.param \
    bfdfaebf0b26be9442faa30b8cec617fe04a808ae2aa3616ece85b92d81ae0ce /app/models/realesr-generalv3/models/realesrgan/realesr-animevideov3-x4.bin \
    c39f063276971559c79dfdcb2586430191d5c1e7cd005f35a50e6305f74560a0 /app/models/realesr-generalv3-wdn/models/realesrgan/realesr-animevideov3-x4.param \
    26a607eb84bd114cde27ea9728de9fdeef4e1c33f4f92d88c5a7822b183857c9 /app/models/realesr-generalv3-wdn/models/realesrgan/realesr-animevideov3-x4.bin \
    | sha256sum -c -

# add web app and local files
COPY /app /app
RUN \
  echo "**** install web app dependencies ****" && \
  python3 -m venv /app/venv && \
  /app/venv/bin/pip install --no-cache-dir -r /app/backend/requirements.txt && \
  mkdir -p /videos/input /videos/output /batch /logs && \
  echo "**** stamp frontend asset URLs with a content hash (cache busting) ****" && \
  ASSET_VERSION="$(cat /app/frontend/app.js /app/frontend/style.css | sha256sum | cut -c1-12)" && \
  sed -i "s/__ASSET_VERSION__/${ASSET_VERSION}/g" /app/frontend/index.html && \
  chown -R abc:abc /app /videos /batch /logs

COPY /root /
RUN chmod +x \
  /etc/s6-overlay/s6-rc.d/init-nginx/run \
  /etc/s6-overlay/s6-rc.d/init-video2x-config/run \
  /etc/s6-overlay/s6-rc.d/svc-video2x-web/run

# linked in the page footer (AGPL-3.0 §13) — override with -e SOURCE_URL=... in a fork
ENV SOURCE_URL="https://github.com/sognix/video2x-webgui"

# ports and volumes
EXPOSE 3000 3001
VOLUME /config /videos /batch /logs
