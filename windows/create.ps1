# ============================================================
#  Create a Docker WordPress Site (PowerShell)
#  Usage: .\create-wp-site.ps1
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

function New-RandomPassword {
    param([int]$Length = 16)
    $chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
    -join (1..$Length | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })
}

Write-Host ""
Write-Color "========================================" "Cyan"
Write-Color "  Docker WordPress Site Creator" "Cyan"
Write-Color "========================================" "Cyan"
Write-Host ""

# --- 1. Check if Docker is installed ---
try {
    $null = Get-Command docker -ErrorAction Stop
} catch {
    Write-Color "Docker is not installed!" "Red"
    Write-Host ""
    Write-Host "Please install Docker Desktop first:"
    Write-Host "  https://www.docker.com/products/docker-desktop/"
    Write-Host ""
    Write-Host "After installing, restart your terminal and run this script again."
    exit 1
}

# --- 2. Check if Docker is running ---
try {
    $dockerInfo = docker info 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Docker not running" }
} catch {
    Write-Color "Docker is installed but not running!" "Red"
    Write-Host ""
    Write-Host "Please start Docker Desktop and try again."
    exit 1
}

Write-Color "  Docker is installed and running" "Green"
Write-Host ""

# --- Resolve sites directory ---
$ScriptDir = Split-Path -Parent $PSScriptRoot
$SitesDir = Join-Path $ScriptDir "sites"
if (-not (Test-Path $SitesDir)) {
    New-Item -ItemType Directory -Path $SitesDir -Force | Out-Null
}

# --- 3. Ask for site name ---
while ($true) {
    $SiteName = Read-Host "Enter a name for your site (e.g. myblog)"
    $SiteName = $SiteName.Trim().ToLower() -replace '\s', ''

    if ([string]::IsNullOrEmpty($SiteName)) {
        Write-Color "Site name cannot be empty. Try again." "Red"
    } elseif ($SiteName -notmatch '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$') {
        Write-Color "Site name can only contain lowercase letters, numbers, and hyphens." "Red"
    } elseif (Test-Path (Join-Path $SitesDir $SiteName)) {
        Write-Color "A site called '$SiteName' already exists. Choose a different name." "Red"
    } else {
        break
    }
}

# --- 4. Ask for site title ---
$defaultTitle = (Get-Culture).TextInfo.ToTitleCase(($SiteName -replace '-', ' '))
$SiteTitle = Read-Host "Site title [$defaultTitle]"
if ([string]::IsNullOrEmpty($SiteTitle)) { $SiteTitle = $defaultTitle }

# --- 5. Ask for admin credentials ---
Write-Host ""
$customCreds = Read-Host "Set a custom admin username and password? (y/N)"

if ($customCreds -match '^[yY]') {
    while ($true) {
        $WpUser = Read-Host "Admin username"
        if ([string]::IsNullOrEmpty($WpUser)) {
            Write-Color "Username cannot be empty." "Red"
        } else { break }
    }
    while ($true) {
        $WpPassword = Read-Host "Admin password (min 8 characters)"
        if ($WpPassword.Length -lt 8) {
            Write-Color "Password must be at least 8 characters." "Red"
        } else { break }
    }
} else {
    $WpUser = "admin"
    $WpPassword = New-RandomPassword
}

# --- 6. Ask for admin email ---
$WpEmail = Read-Host "Admin email [admin@example.com]"
if ([string]::IsNullOrEmpty($WpEmail)) { $WpEmail = "admin@example.com" }

Write-Host ""

# --- 7. Generate database credentials ---
$DbName = "wordpress"
$DbUser = "wp_$SiteName"
$DbPassword = New-RandomPassword
$DbRootPassword = New-RandomPassword

Write-Color "  Generated secure database credentials" "Green"

# --- 8. Create project directory ---
$SitePath = Join-Path $SitesDir $SiteName
New-Item -ItemType Directory -Path $SitePath -Force | Out-Null
$ProjectPath = Resolve-Path $SitePath

Write-Color "  Created project folder: sites\$SiteName\" "Green"

# --- 9. Create .env file ---
$envContent = @"
SITE_NAME=$SiteName
SITE_TITLE=$SiteTitle
DB_NAME=$DbName
DB_USER=$DbUser
DB_PASSWORD=$DbPassword
DB_ROOT_PASSWORD=$DbRootPassword
WP_ADMIN_USER=$WpUser
WP_ADMIN_PASSWORD=$WpPassword
WP_ADMIN_EMAIL=$WpEmail
"@

Set-Content -Path (Join-Path $ProjectPath ".env") -Value $envContent -NoNewline

Write-Color "  Created .env file with all credentials" "Green"

# --- 10. Ensure nginx-proxy is running ---
$proxyRunning = docker ps --filter "name=nginx-proxy" --format "{{.Names}}" 2>&1
if (-not $proxyRunning) {
    Write-Color "Setting up nginx-proxy (one-time, routes *.localhost domains)..." "Cyan"
    docker network create nginx-proxy-network 2>&1 | Out-Null
    docker run -d `
        --name nginx-proxy `
        --restart unless-stopped `
        -p 80:80 `
        --network nginx-proxy-network `
        -v /var/run/docker.sock:/tmp/docker.sock:ro `
        jwilder/nginx-proxy 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Color "Failed to start nginx-proxy. Is port 80 in use?" "Red"
        exit 1
    }
    Write-Color "  nginx-proxy started on port 80" "Green"
} else {
    Write-Color "  nginx-proxy is already running" "Green"
}

$SiteUrl = "http://$SiteName.localhost"

# --- 11. Create docker-compose.yml ---
$composeContent = @'
services:

  db:
    image: mysql:8.0
    container_name: ${SITE_NAME}-db
    restart: unless-stopped
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD}
      MYSQL_DATABASE: ${DB_NAME}
      MYSQL_USER: ${DB_USER}
      MYSQL_PASSWORD: ${DB_PASSWORD}
    volumes:
      - db_data:/var/lib/mysql
    networks:
      - internal
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "-u", "root", "-p${DB_ROOT_PASSWORD}"]
      interval: 5s
      timeout: 5s
      retries: 10

  wordpress:
    image: wordpress:latest
    container_name: ${SITE_NAME}-wordpress
    restart: unless-stopped
    depends_on:
      db:
        condition: service_healthy
    environment:
      VIRTUAL_HOST: ${SITE_NAME}.localhost
      WORDPRESS_DB_HOST: db:3306
      WORDPRESS_DB_NAME: ${DB_NAME}
      WORDPRESS_DB_USER: ${DB_USER}
      WORDPRESS_DB_PASSWORD: ${DB_PASSWORD}
    volumes:
      - wp_data:/var/www/html
    networks:
      - internal
      - nginx-proxy-network

volumes:
  db_data:
  wp_data:

networks:
  internal:
    driver: bridge
  nginx-proxy-network:
    external: true
'@

Set-Content -Path (Join-Path $ProjectPath "docker-compose.yml") -Value $composeContent

Write-Color "  Created docker-compose.yml" "Green"

# --- 12. Pull latest images and start containers ---
Write-Host ""
Write-Color "Pulling latest WordPress and MySQL images..." "Cyan"

Push-Location $ProjectPath
$pullOutput = cmd /c "docker compose pull 2>&1"

Write-Color "Starting containers..." "Cyan"
Write-Color "(This may take a few minutes on first run)" "Cyan"
Write-Host ""

try {
    docker compose up -d
    if ($LASTEXITCODE -ne 0) { throw "docker compose failed" }
} catch {
    Write-Color "Failed to start containers. Check Docker Desktop is running." "Red"
    Pop-Location
    exit 1
}

# --- 13. Wait for WordPress install page to be ready ---
Write-Host ""
Write-Color "Waiting for WordPress to be ready..." "Cyan"

$maxAttempts = 60
$attempt = 0
$wpReady = $false
while ($attempt -lt $maxAttempts) {
    try {
        $headers = @{ Host = "$SiteName.localhost" }
        $response = Invoke-WebRequest -Uri "http://localhost/wp-admin/install.php" -Headers $headers -UseBasicParsing -TimeoutSec 3 -ErrorAction SilentlyContinue
        if ($response.StatusCode -eq 200) {
            $wpReady = $true
            break
        }
    } catch {}
    $attempt++
    Write-Host "." -NoNewline
    Start-Sleep -Seconds 2
}
Write-Host ""

if (-not $wpReady) {
    Write-Color "WordPress did not become ready in time." "Red"
    Write-Host "Check logs with: cd $SiteName; docker compose logs"
    Pop-Location
    exit 1
}

# --- 14. Auto-complete WordPress installation ---
Write-Color "Running WordPress setup wizard automatically..." "Cyan"

$headers = @{ Host = "$SiteName.localhost" }

$installBody = @{
    weblog_title    = $SiteTitle
    user_name       = $WpUser
    admin_password  = $WpPassword
    admin_password2 = $WpPassword
    admin_email     = $WpEmail
    blog_public     = "0"
    pw_weak         = "1"
}

$installAttempts = 0
$installSuccess = $false
while ($installAttempts -lt 5) {
    try {
        $installResponse = Invoke-WebRequest `
            -Uri "http://localhost/wp-admin/install.php?step=2" `
            -Headers $headers `
            -Method POST `
            -Body $installBody `
            -UseBasicParsing `
            -TimeoutSec 30 `
            -ErrorAction Stop

        if ($installResponse.Content -match "Success|wp-login|success|already installed|log-in|login") {
            $installSuccess = $true
            break
        }
    } catch {}
    $installAttempts++
    Start-Sleep -Seconds 3
}

if (-not $installSuccess) {
    Write-Color "  Auto-setup could not be confirmed. You may need to finish setup at:" "Yellow"
    Write-Host "  $SiteUrl/wp-admin/install.php"
} else {
    Write-Color "  WordPress installed and configured!" "Green"
}

# --- 15. Set site URL in the database ---
Write-Color "Setting site URL to $SiteUrl..." "Cyan"

$urlAttempts = 0
$urlSuccess = $false
while ($urlAttempts -lt 5) {
    try {
        $sqlCmd = "UPDATE wp_options SET option_value='$SiteUrl' WHERE option_name IN ('siteurl','home');"
        docker exec "$SiteName-db" mysql -u root "-p$DbRootPassword" $DbName -e $sqlCmd 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $urlSuccess = $true
            break
        }
    } catch {}
    $urlAttempts++
    Start-Sleep -Seconds 2
}

if ($urlSuccess) {
    Write-Color "  Site URL configured!" "Green"
} else {
    Write-Color "  Could not set .localhost URL automatically." "Yellow"
}

Pop-Location

# --- 16. Print results ---
Write-Host ""
Write-Color "========================================" "Green"
Write-Color "  Your WordPress site is live!" "Green"
Write-Color "========================================" "Green"
Write-Host ""
Write-Host "  Site URL:       " -NoNewline
Write-Color $SiteUrl "Cyan"
Write-Host "  Admin panel:    " -NoNewline
Write-Color "$SiteUrl/wp-admin" "Cyan"
Write-Host ""
Write-Host "  Admin login:"
Write-Host "    Username:     $WpUser"
Write-Host "    Password:     $WpPassword"
Write-Host "    Email:        $WpEmail"
Write-Host ""
Write-Host "  Database credentials (saved in sites\$SiteName\.env):"
Write-Host "    DB Name:      $DbName"
Write-Host "    DB User:      $DbUser"
Write-Host "    DB Password:  $DbPassword"
Write-Host ""
Write-Host "  Useful Commands:"
Write-Host "    Stop site:     " -NoNewline
Write-Color "cd sites\$SiteName; docker compose down" "Cyan"
Write-Host "    Start site:    " -NoNewline
Write-Color "cd sites\$SiteName; docker compose up -d" "Cyan"
Write-Host "    Delete site:   " -NoNewline
Write-Color ".\windows\delete-wp-site.ps1" "Cyan"
Write-Host ""
Write-Color "  Search engines are blocked (change in Settings > Reading)" "Yellow"
Write-Color "  Use Chrome or Edge for best .localhost support" "Yellow"
Write-Host ""
