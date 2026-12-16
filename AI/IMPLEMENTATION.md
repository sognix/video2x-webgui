# Implementation notes

Written for Claude Code sessions and contributors who change the code. User-facing docs are
`README.md` and `docs/`; `docs/architecture.md` explains the image, queueing, preview clips
and logs and is not repeated here. Section numbers are referenced from elsewhere; keep them
stable and add new sections at the end.

## 1. Layout

| Path | What |
|---|---|
| `Dockerfile` | Base image, Video2X AppImage (extracted into `/usr`), extra models (section 4), web app |
| `app/backend/catalog.py` | Every processor, model, scale and noise level the UI may offer, plus validation |
| `app/backend/main.py` | FastAPI app: metadata, files, jobs, batches, preview clips, probe, logs; `build_args()` |
| `app/backend/jobs.py` | `JobManager`: one worker per Vulkan device, batch pool, the only place `video2x` is started for jobs |
| `app/frontend/` | Vanilla HTML/JS/CSS, no build step; forms are generated from `/api/meta/processors` |
| `root/etc/s6-overlay/` | s6 services: nginx init, folder init, `svc-video2x-web` (uvicorn as `abc`, cwd `/app/backend`) |
| `unraid/` | Unraid template and icon (the template is also copied into the Community Applications repo at release) |
| `docs/screenshots/` | README and Unraid screenshots (section 6) |

## 2. Catalog

`catalog.py` is the single source of truth for what the UI offers. The combinations were found
by running them against the real CLI on a GPU: the AppImage ships only part of the weights the
CLI's `--help` names. The frontend renders `kind`:

- `simple` (libplacebo, RIFE): independent fields.
- `model-scale` (Real-ESRGAN): model dropdown, its `description` below it, scales per model.
- `model-scale-noise` (Real-CUGAN): scales per model, noise levels per (model, scale).

`validate_processor_options()` checks every request against the catalog; the backend never
trusts the browser.

## 3. Starting Video2X

- `main.build_args()` turns a request into CLI arguments. Single jobs (`/api/jobs`), batches
  (`/api/batch/jobs`) and preview clips (`/api/clips`) all use it.
- All three hand the job to `JobManager` (`start()` / `start_batch()`); `JobManager._run()` is the
  only place a job's `video2x` process is created. Preview clips are jobs of `kind="clip"`.
  Other subprocesses in `main.py` are ffmpeg (cutting a clip), ffprobe (video info) and
  `video2x --list-devices` (device probe, cached).
- Input and output paths are always absolute, so the working directory of the process does not
  matter for them (section 4 relies on that).
- Progress: `video2x` writes progress lines with `\r`; `_run()` splits on `\r` and `\n`,
  `PROGRESS_RE` parses `frame=N/T (P%); fps=..; elapsed=..; remaining=..`.

## 4. Sideloaded models (realesr-generalv3)

Requested in GitHub issue #18. Video2X 6.4.0 (January 2025) has no `realesr-generalv3`; the
weights were added upstream later (commit `afa37f9`, February 2025) and no release followed.

**How Video2X 6.4.0 loads a Real-ESRGAN model** (checked in the 6.4.0 source):

1. `tools/video2x/src/validators.cpp` accepts only `realesr-animevideov3`,
   `realesrgan-plus-anime`, `realesrgan-plus`; any other name stops the CLI.
2. `src/filter_realesrgan.cpp` builds `models/realesrgan/<name>-x<scale>.{param,bin}`.
3. `src/fsutils.cpp` `find_resource()` tries, first hit wins: the path relative to the
   **working directory**, `$APPDIR/usr/share/video2x/`, `/usr/local/share/video2x/`,
   `/usr/share/video2x/` (where the image has the bundled models), next to the executable.
4. The files go to librealesrgan; from here the name plays no role (input blob `data`, output
   `output`, prepadding 10, tile size from the GPU heap budget, scale from `-s`).

**The trick:** the Dockerfile downloads the generalv3 weights from a pinned upstream commit
(sha256-checked) and stores each variant under the file name `realesr-animevideov3-x4` in its
own folder: `/app/models/realesr-generalv3/models/realesrgan/` and
`/app/models/realesr-generalv3-wdn/models/realesrgan/`. A job with one of these models gets
`--realesrgan-model realesr-animevideov3` and runs with that folder as working directory, so
step 3 finds the generalv3 file first. Never put such files under `/usr/local/share/video2x`:
Video2X always looks there, so every animevideov3 job would get them.

**Why it is sound:** the new `.param` files have the same input/output blobs as animevideov3,
librealesrgan is the same commit in 6.4.0 and upstream master, and master changed only the
file-name logic for generalv3, nothing in loading or inference.

**Code:**
- `catalog.py`: model entries with `video2x_model` (name passed to Video2X) and `workdir`;
  `renamed_model()` returns both for a request, else `None`.
- `_drop_models_without_files()` removes such a model at import if a file is missing. A missing
  file would not fail the job: Video2X would fall back to its own animevideov3 silently.
  The same is why these models offer only scale 4 (only `-x4` weights exist).
- `main.py`: `build_args()` passes `video2x_model`; job, batch and clip pass `renamed_model`
  to `JobManager`.
- `jobs.py`: `Job.renamed_model`; `_run()` writes a `[webgui]` line into the job log (UI and
  file) saying which model really runs and under which name, then starts the process with
  `cwd=workdir`.
- Transparency (user's requirement): the catalog entry has a `warning` next to its
  `description` ("Sideloaded: not officially part of Video2X 6.4.0, so no guarantee it works or
  keeps working", plus the name in the log). `app.js` shows it below the description as
  "⚠ ..." in amber (`.hint.caution`, `--warn`: `#b45309` light, `#fbbf24` dark), hidden for
  models without one. Amber, not the red `--danger`, on purpose (user: red is too much).
  README and `NOTICE.md` (origin, BSD-3-Clause) say so too.

**wdn:** in Real-ESRGAN, `realesr-general-wdn-x4v3` is the *weak denoise* variant. It keeps more
grain and texture; plain generalv3 denoises strongly. Upstream master loads the wdn file when
`-n > 0`; here it is a separate model entry. Seen in a side-by-side test (section 7).

**When a Video2X release ships generalv3:** remove `video2x_model`/`workdir` from both entries
(maybe turn wdn into a noise option like upstream), delete the Dockerfile download block and
its `NOTICE.md` section, and update the README model list.

## 5. Known problems

- **Black output on an RDNA3 card:** in the container, Video2X 6.4.0 wrote only black frames on
  a Radeon RX 7900 XTX (RADV NAVI31, Mesa 25.2.8 from the image), with the bundled
  animevideov3 as well; the job reported success. The Intel iGPU of the same machine produced
  correct output. Cause not investigated (ncnn/Vulkan on RDNA3 with this Mesa is a guess).
- hwaccel decode and NVENC encoding fail in Video2X itself (see README).

## 6. Screenshots

`docs/screenshots/` (`status.png`, `run-batch.png`, `preview-clip.png`, `run-model.png`) are
used by the README and, by raw URL on `main`, by `<Screenshot>` elements in the Unraid
template. They are made without a real GPU:

- A stand-in `video2x` script (set via the backend's `VIDEO2X_BIN` env var): `--list-devices`
  prints two made-up NVIDIA cards plus llvmpipe; a job prints log lines
  (`[YYYY-MM-DD HH:MM:SS] [info] ...`) and progress lines in Video2X's format, sleeps a
  configurable time per frame (read from a file, so a running batch can be slowed down), and
  writes the output with ffmpeg scaled by `-s`.
- Synthetic inputs from ffmpeg `testsrc2` (320x240): `/videos/input/holiday-2009.mp4`
  (20 s) and `/batch/Example Show/Example.Show.S01E01..08.mkv` (75 s each).
- The test image runs without a published port and without GPU; headless Chromium reaches it
  over the container IP and is driven over the DevTools protocol (Node's built-in WebSocket):
  viewport 1000x900, `prefers-color-scheme: dark`, scrollbars hidden. `run-model.png` and
  `preview-clip.png` are element clips, `run-batch.png` the viewport, `status.png` the full
  page while a batch runs (first files fast, then slowed down so two jobs show mid-way).

## 7. Test log

- **2026-12-16, sideloaded models** (Video2X 6.4.0 in the test image, 320x240 testsrc2 clip with
  noise, x4): strace shows the process opening `models/realesrgan/realesr-animevideov3-x4.*`
  relative to the working directory. On the Intel iGPU all three runs (bundled animevideov3,
  generalv3, generalv3-wdn) succeeded with 70 distinct frames each, and the outputs differ
  from each other (PSNR 34-36 dB); generalv3 took about twice as long as animevideov3
  (twice the conv layers). On the RDNA3 card all three were black (section 5). The catalog
  hides the models when their files are missing and rejects scale 2.
