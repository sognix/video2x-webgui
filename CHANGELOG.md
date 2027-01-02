# Changelog

All notable changes to this project. Versions follow [Semantic Versioning](https://semver.org/);
each release also names the Video2X version its image was built with.

## [v1.1.1] - 2027-01-02

Built with Video2X 6.4.0.

- [NEW] Updated backend dependencies: FastAPI 0.170.4, Uvicorn 0.58.0, python-multipart 0.0.37.

## [v1.1.0] - 2026-12-16

Built with Video2X 6.4.0.

- [NEW] Added realesr-generalv3 and realesr-generalv3-wdn as selectable 4x Real-ESRGAN models. [WARN] Not officially supported by video2x.
- [NEW] Added a warning when a model is not officially included in the bundled Video2X release.
- [NEW] Added a job log note when a model is passed to Video2X under a different model name.
- [NEW] Added screenshots to the Unraid template.

## [v1.0.4] - 2026-12-06

Built with Video2X 6.4.0.

- Updated backend dependencies to the latest stable versions.

## [v1.0.3] - 2026-11-05

Built with Video2X 6.4.0.

- Images are pushed with a plain Docker v2 manifest again, so the Unraid update check
  works (it showed "not available" for images with an OCI manifest).

## [v1.0.2] - 2026-11-05

Built with Video2X 6.4.0.

- Dependency updates: FastAPI 0.162.0, Uvicorn 0.54.0.

## [v1.0.1] - 2026-10-02

Built with Video2X 6.4.0.

- Unraid template (`unraid/video2x-webgui.xml`) for Community Applications.
- The "no Vulkan device" hint in job logs now also covers Intel/AMD GPUs (`/dev/dri`).

## [v1.0.0] - 2026-09-24

First public release.

Built with Video2X 6.4.0.

- Web UI for every Video2X CLI option (Real-ESRGAN, Real-CUGAN, libplacebo/Anime4K, RIFE),
  offering only model/scale/noise combinations that work.
- Single files and batch folders; batch outputs mirror the input folder, finished inputs
  move to `done/`.
- One queue per GPU plus a shared batch pool: whichever selected GPU is free takes the
  next batch file.
- Status tab with per-GPU and per-batch progress, time estimates, cancel per job / GPU /
  batch, running/waiting counts in the page title and browser notifications.
- Preview clips rendered with the current settings and played in the browser.
- Video info (resolution, frame rate, duration, output size) via ffprobe.
- Logs tab to read and delete the per-job log files.
