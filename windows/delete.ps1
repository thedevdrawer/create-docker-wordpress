# ============================================================
#  Delete a Docker WordPress Site (PowerShell)
#  Usage: .\delete-wp-site.ps1
# ============================================================

$ErrorActionPreference = "Stop"

function Write-Color {
    param(
        [string]$Text,
        [string]$Color = "White",
        [switch]$NoNewline
    )
    Write-Host $Text -ForegroundColor $Color -NoNewline:$NoNewline
}

Write-Host ""
Write-Color "========================================" "Cyan"
Write-Color "  Docker WordPress Site Remover" "Cyan"
Write-Color "========================================" "Cyan"
Write-Host ""

# --- Resolve sites directory ---
$ScriptDir = Split-Path -Parent $PSScriptRoot
$SitesDir = Join-Path $ScriptDir "sites"

if (-not (Test-Path $SitesDir)) {
    Write-Color "No sites folder found." "Yellow"
    exit 0
}

# --- List existing sites ---
$sites = Get-ChildItem -Path $SitesDir -Directory | Where-Object {
    Test-Path (Join-Path $_.FullName "docker-compose.yml")
}

if ($sites.Count -eq 0) {
    Write-Color "No WordPress sites found in this folder." "Yellow"
    exit 0
}

Write-Host "Found sites:"
$i = 1
foreach ($site in $sites) {
    $running = docker ps --filter "name=$($site.Name)-wordpress" --format "{{.Names}}" 2>&1
    if ($running) {
        Write-Host "  $i) $($site.Name) " -NoNewline
        Write-Color "(running)" "Green"
    } else {
        Write-Host "  $i) $($site.Name) " -NoNewline
        Write-Color "(stopped)" "DarkGray"
    }
    $i++
}
Write-Host ""

# --- Ask which site to delete ---
while ($true) {
    $choice = Read-Host "Enter the site name or number to delete (or 'q' to quit)"

    if ($choice -eq 'q') { exit 0 }

    # Check if they entered a number
    if ($choice -match '^\d+$') {
        $idx = [int]$choice - 1
        if ($idx -ge 0 -and $idx -lt $sites.Count) {
            $SiteName = $sites[$idx].Name
            break
        } else {
            Write-Color "Invalid number. Try again." "Red"
        }
    } else {
        # Check if they entered a valid site name
        $match = $sites | Where-Object { $_.Name -eq $choice }
        if ($match) {
            $SiteName = $choice
            break
        } else {
            Write-Color "Site '$choice' not found. Try again." "Red"
        }
    }
}

# --- Confirm deletion ---
Write-Host ""
Write-Color "WARNING: This will permanently delete:" "Red"
Write-Host "  - All WordPress files and content"
Write-Host "  - The MySQL database and all data"
Write-Host "  - The $SiteName\ folder"
Write-Host ""
$confirm = Read-Host "Type '$SiteName' to confirm deletion"

if ($confirm -ne $SiteName) {
    Write-Color "Cancelled." "Yellow"
    exit 0
}

Write-Host ""

# --- Stop and remove containers + volumes ---
$sitePath = Join-Path $SitesDir $SiteName
Push-Location $sitePath

Write-Color "Stopping containers..." "Cyan"
$stopOutput = cmd /c "docker compose down -v 2>&1"
Write-Color "  Containers and volumes removed" "Green"

Pop-Location

# --- Remove the folder ---
Write-Color "Deleting folder $SiteName\..." "Cyan"
Remove-Item -Recurse -Force $sitePath
Write-Color "  Folder deleted" "Green"

Write-Host ""
Write-Color "========================================" "Green"
Write-Color "  $SiteName has been deleted" "Green"
Write-Color "========================================" "Green"
Write-Host ""
