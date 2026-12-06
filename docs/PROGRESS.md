# Progress and handoff

Read **Status**, **Now** and the latest handoff entry at the start of every session, and
update them at the end (see `AGENTS.md` → Session protocol). Keep this file short: when the
handoff log grows past about three entries, move the older ones to `docs/history/`.

## Status

**Version:** 1.3.0 · **Status:** complete (concluded with the user on 2026-11-05). Launch with `start.cmd`; install or update with `setup.cmd`. Feature
work is finished; only dependency updates are expected. **Health:** green: every feature
was verified end to end on the RTX 4060, and unit, API and browser tests pass in CI.

## Task board

### Done in v1.1 (agreed with the user on 2026-10-24, one PR each)
- [x] **Clean garments before try-on:** BiRefNet on CPU, cached, on by default (ADR-011)
- [x] **Persist looks** (SQLite + PNG files) so they survive a server restart
- [x] **Upload your own garments** in the web app (delete applies to uploads only), with incremental indexing (ADR-012)
- [x] **One-command start scripts** (`start.ps1` / `start.sh`)
- [x] **Browser end-to-end test** (Playwright) in CI, plus a screenshot script
- [x] **Screenshot of a finished try-on** for the README and user guide (no blur needed)

### Now
- _(nothing: the project is complete)_

### Possible future work
Not planned; listed so a future contributor knows where to start.
- Tag accuracy report: hand-label ~50 photos and publish per-tag accuracy in `reports/`
- Run `start.sh` end to end on Linux/macOS (only syntax-checked so far; WSL would do)
- GPU garment cleaning on cards with more than 8 GB, or the 213 MB BiRefNet `swin_v1_tiny` variant (ADR-011)
- Docker image and a public demo (needs a licensed catalogue, see ADR-004)

### Skipped by the user (2026-10-24)
- Docker image: not needed for local use; the start scripts cover it
- Tag accuracy report: maybe later
- Licensed demo catalogue from the user's own clothes: the user doesn't want to share their wardrobe

### Done
- [x] v0.1.0: zero-shot tagging, search, old-vs-new evaluation, professional repo setup
- [x] v0.2.0: virtual try-on (FASHN VTON v1.5), GPU pose fix, "model" photo-type default
- [x] v0.3.0: Mirror web app (React + FastAPI), combined search, async try-on jobs
- [x] v1.0.0: removed Gradio, reorganized docs (user, setup, API and development guides), dependency updates, releases tagged
- [x] v1.1.0: garment cleaning, saved looks, your own garments, one-command start, Playwright e2e + CI, real screenshots, combined dependency updates
- [x] v1.1.1: dependency updates (#28); project concluded
- [x] v1.2.0: one command (`start.cmd` / `start.sh`) does setup, updates, try-on and opens the browser; empty wardrobe supported
- [x] v1.3.0: `start.cmd` only launches (no downloads or updates); `setup.cmd` installs and updates; dependency updates (#38)

## Known issues
- Try-on is still poor on heavily wrinkled garments photographed on beds; garment cleaning removes backgrounds, props and text but can't fix the garment's shape.
- Try-on slows to 10+ min when another process holds the GPU (the Windows driver spills to RAM). `/api/health` warns about this.
- Tags are zero-shot and haven't been measured against hand labels. Bright colours on multi-colour prints are sometimes tagged "multicolored".
- Queued or running try-ons are lost if the server restarts mid-job (finished ones are saved as looks).
- The first try-on of each garment takes ~15 s longer while it's cleaned on the CPU (then cached).

## Handoff log
Newest first. Older entries: [`history/handoffs-2026-10.md`](history/handoffs-2026-10.md).

```
### YYYY-MM-DD · <agent/person>
**Did:** ...
**Next:** ...
**Watch out:** ...
```

### 2026-12-07 · Claude Code (Opus 5.5): v1.3.0
**Did:** at the user's request, split launching from setup: `start.cmd` / `./start.sh` only launch (never download, install, rebuild or re-index; open a running app; say "run setup.cmd" if something is missing), and the new `setup.cmd` / `./start.sh --setup` installs and updates (#37). Combined Dependabot #30–#35 into #38 (jsdom 31 prints CSS zeros as `0px`, so one test now matches the percentage). Released v1.3.0.

**Next:** nothing planned. Combine future Dependabot PRs into one and keep the ruff pin identical in `pyproject.toml`, `.pre-commit-config.yaml` and `ci.yml`.

**Watch out:** launching never rebuilds, so after changing the frontend run `npm --prefix web run build` (or `setup.cmd`) before `start.cmd`. Photos copied into `data/shirts` by hand are indexed by the next `setup.cmd`.

### 2026-12-07 · Claude Code (Opus 5.5): one command (v1.2.0)
**Did:** at the user's request ("one command, nothing else to do"): added `start.cmd`; the start scripts now switch try-on on automatically with an NVIDIA GPU, refresh the package, web build and index when their inputs change, open the browser when the app answers, and just open the app if it's already running; `fashion-search index` accepts an empty folder. Fixed two start-script problems found while timing it: Windows' ~2 s retry on refused local connections, and `Get-ChildItem -Recurse` on file paths scanning `web/node_modules`. Fast path is ~2 s. Tested on Windows (first run, fast path, rebuild on source change, already running, busy port); 65 pytest; `start.sh` syntax-checked only.

**Next:** nothing planned.

**Watch out:** the start scripts decide what to redo by file times and the photo count; if you add a new input (e.g. another config file the build reads), add it to the checks in both scripts.

### 2026-11-05 · Claude Code (Opus 5.5): project concluded
**Did:** merged the combined dependency update #28 (closed Dependabot #23–#27; ruff pins kept in step), released v1.1.1, and marked the project complete at the user's request: README status, this board ("Possible future work" instead of a plan), and the oldest handoff archived. No new testing was done in this session, as the user asked.

**Next:** nothing planned. Expect only Dependabot updates: combine them into one PR and keep the ruff version identical in `pyproject.toml`, `.pre-commit-config.yaml` and `ci.yml`.

**Watch out:** the GPU on the dev machine is shared with the user's other jobs; check `nvidia-smi` before any real try-on, and never stop processes you didn't start.
