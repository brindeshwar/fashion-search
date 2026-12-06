#!/usr/bin/env bash
# Fashion Search (Linux/macOS). Launch the app, or install/update it with --setup.
#
#   ./start.sh                  launch: start the app and open the browser; never downloads,
#                               installs, rebuilds or re-indexes anything
#   ./start.sh --setup          install or update (skips what's up to date), then exit; try-on
#                               is installed when an NVIDIA GPU is present
#   ./start.sh --setup --no-tryon     ... without try-on
#   ./start.sh --setup --with-tryon   ... with try-on even without an NVIDIA GPU (very slow)
#   ./start.sh --port 9000      --no-browser
set -euo pipefail
cd "$(dirname "$0")"

no_tryon=0
with_tryon=0
port=8000
setup=0
no_browser=0
while [ $# -gt 0 ]; do
  case "$1" in
    --no-tryon) no_tryon=1 ;;
    --with-tryon) with_tryon=1 ;;
    --port) port="$2"; shift ;;
    --setup) setup=1 ;;
    --no-browser) no_browser=1 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

step() { printf '\n==> %s\n' "$1"; }
need() { command -v "$1" >/dev/null || { echo "$1 not found. $2" >&2; exit 1; }; }
open_url() {
  [ "$no_browser" = 1 ] && return 0
  if command -v xdg-open >/dev/null; then xdg-open "$1" >/dev/null 2>&1 &
  elif command -v open >/dev/null; then open "$1"
  fi
}
health() { curl -fsS -m 3 "http://127.0.0.1:$port/api/health" >/dev/null 2>&1; }
# True when any file under the given paths is newer than $1 (or $1 is missing).
newer_than() {
  local target="$1"; shift
  [ -e "$target" ] || return 0
  [ -n "$(find "$@" -type f -newer "$target" -print -quit 2>/dev/null)" ]
}

url="http://127.0.0.1:$port"

# Already running? Then there's nothing to set up: just show it.
if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
  if health; then
    if [ "$setup" = 1 ]; then
      echo "Mirror is running at $url. Stop it first (Ctrl+C in its terminal), then run setup again." >&2
      exit 1
    fi
    step "Mirror is already running at $url"
    open_url "$url"
    exit 0
  fi
  echo "Port $port is used by another program. Close it, or run: ./start.sh --port 9000" >&2
  exit 1
fi

gpu=0; command -v nvidia-smi >/dev/null && gpu=1
tryon=0
if { [ "$gpu" = 1 ] || [ "$with_tryon" = 1 ]; } && [ "$no_tryon" = 0 ]; then tryon=1; fi
py=.venv/bin/python
cli=.venv/bin/fashion-search
stamp=.venv/.fashion-search-installed

# Launch only: never download, install, rebuild or re-index. That's --setup's job.
if [ "$setup" = 0 ]; then
  missing=""
  for f in "$py" web/dist/index.html artifacts/index/embeddings.npy; do [ -e "$f" ] || missing="$missing $f"; done
  if [ -n "$missing" ]; then
    echo "Mirror isn't set up yet (missing:$missing). Run ./start.sh --setup once, then ./start.sh." >&2
    exit 1
  fi
else
  # 1. Python environment (re-done when pyproject.toml is newer than the last install)
  if [ ! -x "$py" ]; then
    need python3 "Install Python 3.10+ and run this again."
    step "Creating the Python environment (first run only)"
    python3 -m venv .venv
    "$py" -m pip install --upgrade pip
    if [ "$gpu" = 1 ]; then torch_index=cu126; else torch_index=cpu; fi
    step "Installing PyTorch ($torch_index)"
    "$py" -m pip install torch torchvision --index-url "https://download.pytorch.org/whl/$torch_index"
  fi
  if [ "$tryon" = 1 ]; then extras='.[tryon]'; else extras='.'; fi
  if newer_than "$stamp" pyproject.toml || { [ "$tryon" = 1 ] && ! grep -q tryon "$stamp" 2>/dev/null; }; then
    step "Installing fashion-search$([ "$tryon" = 1 ] && echo ' with virtual try-on')"
    "$py" -m pip install -e "$extras"
    echo "$extras" > "$stamp"
  fi

  # 2. Try-on weights (~3.2 GB, first run only)
  if [ "$tryon" = 1 ]; then
    ready=$("$py" -c "from fashion_search import tryon, garment; print(tryon.is_available() and garment.weights_ready())" 2>/dev/null || true)
    if [ "$ready" != True ]; then
      step "Downloading virtual try-on models (~3.2 GB, first run only)"
      "$cli" tryon-download
    fi
  fi

  # 3. Web app (re-built when its sources or dependencies change)
  if newer_than web/node_modules/.package-lock.json web/package-lock.json; then
    need npm "Install Node.js 20+ and run this again."
    step "Installing web app dependencies"
    npm --prefix web ci
  fi
  if newer_than web/dist/index.html web/src web/public web/index.html web/package.json \
      web/package-lock.json web/vite.config.ts; then
    need npm "Install Node.js 20+ and run this again."
    step "Building the web app"
    npm --prefix web run build
  fi

  # 4. Search index (re-built when the number of photos changes; an empty folder is fine)
  mkdir -p data/shirts
  photos=$(find data/shirts -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
    -o -iname '*.webp' -o -iname '*.bmp' \) | wc -l | tr -d ' ')
  indexed=-1
  [ -f artifacts/index/catalog.csv ] && indexed=$(( $(wc -l < artifacts/index/catalog.csv) - 1 ))
  if [ "$indexed" != "$photos" ]; then
    step "Indexing $photos photo(s) in data/shirts"
    "$cli" index
  fi
  step "Setup complete"
  exit 0
fi


# 5. Start, and open the browser as soon as the app answers
step "Starting Mirror on $url  (Ctrl+C to stop)"
( for _ in $(seq 120); do if health; then open_url "$url"; exit 0; fi; sleep 1; done ) &
exec "$cli" serve --port "$port"
