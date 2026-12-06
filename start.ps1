<#
.SYNOPSIS
    Fashion Search on Windows. start.cmd launches the app; setup.cmd installs or updates it.

.DESCRIPTION
    Launch (default, what start.cmd runs): starts the app and opens it in your browser. It never
    downloads, installs, rebuilds or re-indexes anything. If the app is already running, it just
    opens it. If something was never set up, it says so and stops.

    Setup (-Setup, what setup.cmd runs): installs or updates everything, skipping what's already
    up to date, then exits:
      - the Python environment (CUDA PyTorch if an NVIDIA GPU is present, otherwise CPU),
        reinstalled when pyproject.toml changes (for example after a git pull)
      - virtual try-on and its models (~3.2 GB), when an NVIDIA GPU is present
      - the web app, rebuilt when its sources change
      - the search index, rebuilt when the number of photos in data\shirts changes
        (an empty folder is fine: add garments in the app with "Add yours")

.PARAMETER Setup
    Install or update instead of launching (setup.cmd passes this).

.PARAMETER NoTryOn
    With -Setup: don't install virtual try-on, even when an NVIDIA GPU is present.

.PARAMETER WithTryOn
    With -Setup: install try-on even without an NVIDIA GPU (it will be very slow on CPU).

.PARAMETER Port
    Port for the web app (default 8000).

.PARAMETER NoBrowser
    Don't open the browser.

.EXAMPLE
    .\start.cmd
    .\setup.cmd
    .\setup.cmd -NoTryOn
#>
param(
    [switch]$NoTryOn,
    [switch]$WithTryOn,
    [int]$Port = 8000,
    [switch]$Setup,
    [switch]$NoBrowser
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Need($cmd, $hint) {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { throw "$cmd not found. $hint" }
}
# Windows PowerShell's 'Stop' preference ignores native programs, so check exit codes.
function Run {
    $exe, $rest = $args
    & $exe @rest
    if ($LASTEXITCODE -ne 0) { throw "Failed (exit $LASTEXITCODE): $exe $rest" }
}
function PortInUse($p) {
    # A short timeout: Windows retries refused local connections for ~2 s otherwise.
    $c = New-Object System.Net.Sockets.TcpClient
    try { $c.ConnectAsync('127.0.0.1', $p).Wait(300) -and $c.Connected } catch { $false } finally { $c.Close() }
}
function MirrorRunning($p) {
    try { (Invoke-RestMethod "http://127.0.0.1:$p/api/health" -TimeoutSec 3).version -ne $null }
    catch { $false }
}
# True when any file matched by $paths is newer than $target (or $target is missing).
function NewerThan($target, [string[]]$paths) {
    if (-not (Test-Path $target)) { return $true }
    $since = (Get-Item $target).LastWriteTime
    foreach ($p in $paths) {
        if (-not (Test-Path $p)) { continue }
        # Recurse into folders only: -Recurse on a file path searches its whole parent folder
        # (node_modules included) for files with that name.
        $files = if (Test-Path $p -PathType Container) { Get-ChildItem $p -File -Recurse } else { Get-Item $p }
        if ($files | Where-Object { $_.LastWriteTime -gt $since } | Select-Object -First 1) { return $true }
    }
    return $false
}

$url = "http://127.0.0.1:$Port"

# Already running? Then there's nothing to set up: just show it.
if (PortInUse $Port) {
    if (MirrorRunning $Port) {
        # A running app locks .venv\Scriptsashion-search.exe, which breaks a reinstall.
        if ($Setup) { throw "Mirror is running at $url. Close its window first, then run setup.cmd again." }
        Step "Mirror is already running at $url"
        if (-not $NoBrowser) { Start-Process $url }
        exit 0
    }
    throw "Port $Port is used by another program. Close it, or run: .\start.cmd -Port 9000"
}

$gpu = [bool](Get-Command nvidia-smi -ErrorAction SilentlyContinue)
$tryOn = ($gpu -or $WithTryOn) -and -not $NoTryOn
$py = '.venv\Scripts\python.exe'
$cli = '.venv\Scripts\fashion-search.exe'
$stamp = '.venv\.fashion-search-installed'

# Launch only: never download, install, rebuild or re-index. Setup is setup.cmd's job.
if (-not $Setup) {
    $missing = @($py, 'web\dist\index.html', 'artifacts\index\embeddings.npy') |
        Where-Object { -not (Test-Path $_) }
    if ($missing) {
        throw "Mirror isn't set up yet (missing: $($missing -join ', ')). Run setup.cmd once, then start.cmd."
    }
}
else {
    # 1. Python environment (re-done when pyproject.toml is newer than the last install)
    if (-not (Test-Path $py)) {
        Need 'python' 'Install Python 3.10+ from https://www.python.org/downloads/ and run this again.'
        Step 'Creating the Python environment (first run only)'
        Run python -m venv .venv
        Run $py -m pip install --upgrade pip
        $torchIndex = if ($gpu) { 'cu126' } else { 'cpu' }
        Step "Installing PyTorch ($torchIndex)"
        Run $py -m pip install torch torchvision --index-url "https://download.pytorch.org/whl/$torchIndex"
    }
    $extras = if ($tryOn) { '.[tryon]' } else { '.' }
    if ((NewerThan $stamp @('pyproject.toml')) -or ($tryOn -and -not (Select-String -Quiet -Path $stamp -Pattern 'tryon' -ErrorAction SilentlyContinue))) {
        Step "Installing fashion-search$(if ($tryOn) { ' with virtual try-on' })"
        Run $py -m pip install -e $extras
        Set-Content -Path $stamp -Value $extras -Encoding ascii
    }

    # 2. Try-on weights (~3.2 GB, first run only)
    if ($tryOn) {
        $check = 'from fashion_search import tryon, garment; print(tryon.is_available() and garment.weights_ready())'
        if ((& $py -c $check 2>$null) -ne 'True') {
            Step 'Downloading virtual try-on models (~3.2 GB, first run only)'
            Run $cli tryon-download
        }
    }

    # 3. Web app (re-built when its sources or dependencies change)
    $webSources = @('web\src', 'web\public', 'web\index.html', 'web\package.json', 'web\package-lock.json', 'web\vite.config.ts')
    if ((NewerThan 'web\node_modules\.package-lock.json' @('web\package-lock.json'))) {
        Need 'npm' 'Install Node.js 20+ from https://nodejs.org/ and run this again.'
        Step 'Installing web app dependencies'
        Run npm --prefix web ci
    }
    if (NewerThan 'web\dist\index.html' $webSources) {
        Need 'npm' 'Install Node.js 20+ from https://nodejs.org/ and run this again.'
        Step 'Building the web app'
        Run npm --prefix web run build
    }

    # 4. Search index (re-built when the number of photos changes; an empty folder is fine)
    New-Item -ItemType Directory -Force 'data\shirts' | Out-Null
    $photos = @(Get-ChildItem 'data\shirts' -File | Where-Object { $_.Extension -match '^\.(jpe?g|png|webp|bmp)$' }).Count
    $indexed = if (Test-Path 'artifacts\index\catalog.csv') {
        (@(Get-Content 'artifacts\index\catalog.csv').Count - 1)
    } else { -1 }
    if ($indexed -ne $photos) {
        Step "Indexing $photos photo$(if ($photos -ne 1) { 's' }) in data\shirts"
        Run $cli index
    }
    Step 'Setup complete'
    exit 0
}


# 5. Start, and open the browser as soon as the app answers
Step "Starting Mirror on $url  (keep this window open; Ctrl+C or close it to stop)"
if (-not $NoBrowser) {
    Start-Job -ArgumentList $url {
        param($u)
        for ($i = 0; $i -lt 120; $i++) {
            try { Invoke-RestMethod "$u/api/health" -TimeoutSec 2 | Out-Null; Start-Process $u; return }
            catch { Start-Sleep 1 }
        }
    } | Out-Null
}
& $cli serve --port $Port
