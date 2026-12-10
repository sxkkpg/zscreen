# Push local changes to GitHub. GitHub Actions then builds a new MotoLink.ipa.
# Usage (PowerShell, in the repo folder):  .\scripts\update.ps1 "what changed"
param([string]$Message = "Update")

$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "git is not installed. Run: winget install Git.Git" -ForegroundColor Red
    exit 1
}

git add -A
$pending = git status --porcelain
if (-not $pending) {
    Write-Host "Nothing to commit." -ForegroundColor Yellow
    exit 0
}
git commit -m $Message
git push
Write-Host "Pushed. Watch the build under the repository's Actions tab." -ForegroundColor Green
