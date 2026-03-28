#!/bin/bash

# ============================================================
#  Create a Docker WordPress Site
#  Usage: bash create-wp-site.sh
# ============================================================

set -e

# --- Colors for output ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

echo ""
echo -e "${CYAN}${BOLD}========================================${NC}"
echo -e "${CYAN}${BOLD}  Docker WordPress Site Creator${NC}"
echo -e "${CYAN}${BOLD}========================================${NC}"
echo ""

# --- 1. Check if Docker is installed ---
if ! command -v docker &> /dev/null; then
    echo -e "${RED}Docker is not installed!${NC}"
    echo ""
    echo "Please install Docker Desktop first:"
    echo "  Windows/Mac: https://www.docker.com/products/docker-desktop/"
    echo "  Linux:       https://docs.docker.com/engine/install/"
    echo ""
    echo "After installing, restart your terminal and run this script again."
    exit 1
fi

# --- 2. Check if Docker is running ---
if ! docker info &> /dev/null 2>&1; then
    echo -e "${RED}Docker is installed but not running!${NC}"
    echo ""
    echo "Please start Docker Desktop and try again."
    exit 1
fi

echo -e "${GREEN}âœ“ Docker is installed and running${NC}"
echo ""

# --- Resolve sites directory ---
SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SITES_DIR="$SCRIPT_DIR/sites"
mkdir -p "$SITES_DIR"

# --- Helper: generate random password ---
generate_password() {
    if command -v openssl &> /dev/null; then
        openssl rand -base64 16 | tr -dc 'A-Za-z0-9' | head -c 16
    else
        cat /dev/urandom | tr -dc 'A-Za-z0-9' | head -c 16
    fi
}

# --- Helper: title case ---
title_case() {
    echo "$1" | sed 's/-/ /g' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) tolower(substr($i,2))}1'
}

# --- 3. Ask for site name ---
while true; do
    read -p "$(echo -e ${BOLD}"Enter a name for your site (e.g. myblog): "${NC})" SITE_NAME
    SITE_NAME=$(echo "$SITE_NAME" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')

    if [[ -z "$SITE_NAME" ]]; then
        echo -e "${RED}Site name cannot be empty. Try again.${NC}"
    elif [[ ! "$SITE_NAME" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
        echo -e "${RED}Site name can only contain lowercase letters, numbers, and hyphens.${NC}"
    elif [ -d "$SITES_DIR/$SITE_NAME" ]; then
        echo -e "${RED}A site called '$SITE_NAME' already exists. Choose a different name.${NC}"
    else
        break
    fi
done

# --- 4. Ask for site title ---
DEFAULT_TITLE=$(title_case "$SITE_NAME")
read -p "Site title [$DEFAULT_TITLE]: " SITE_TITLE
SITE_TITLE=${SITE_TITLE:-$DEFAULT_TITLE}

# --- 5. Ask for admin credentials ---
echo ""
read -p "Set a custom admin username and password? (y/N): " CUSTOM_CREDS

if [[ "$CUSTOM_CREDS" =~ ^[yY] ]]; then
    while true; do
        read -p "Admin username: " WP_USER
        if [[ -z "$WP_USER" ]]; then
            echo -e "${RED}Username cannot be empty.${NC}"
        else
            break
        fi
    done
    while true; do
        read -p "Admin password (min 8 characters): " WP_PASSWORD
        if [[ ${#WP_PASSWORD} -lt 8 ]]; then
            echo -e "${RED}Password must be at least 8 characters.${NC}"
        else
            break
        fi
    done
else
    WP_USER="admin"
    WP_PASSWORD=$(generate_password)
fi

# --- 6. Ask for admin email ---
read -p "Admin email [admin@example.com]: " WP_EMAIL
WP_EMAIL=${WP_EMAIL:-admin@example.com}

echo ""

# --- 7. Generate database credentials ---
DB_NAME="wordpress"
DB_USER="wp_${SITE_NAME}"
DB_PASSWORD=$(generate_password)
DB_ROOT_PASSWORD=$(generate_password)

echo -e "${GREEN}âœ“ Generated secure database credentials${NC}"

# --- 8. Create project directory ---
mkdir -p "$SITES_DIR/$SITE_NAME"
cd "$SITES_DIR/$SITE_NAME"

echo -e "${GREEN}âœ“ Created project folder: sites/${SITE_NAME}/${NC}"

# --- 9. Create .env file ---
cat > .env <<EOF
SITE_NAME=${SITE_NAME}
SITE_TITLE=${SITE_TITLE}
DB_NAME=${DB_NAME}
DB_USER=${DB_USER}
DB_PASSWORD=${DB_PASSWORD}
DB_ROOT_PASSWORD=${DB_ROOT_PASSWORD}
WP_ADMIN_USER=${WP_USER}
WP_ADMIN_PASSWORD=${WP_PASSWORD}
WP_ADMIN_EMAIL=${WP_EMAIL}
EOF

echo -e "${GREEN}âœ“ Created .env file with all credentials${NC}"

# --- 10. Ensure nginx-proxy is running ---
PROXY_RUNNING=$(docker ps --filter "name=nginx-proxy" --format "{{.Names}}" 2>/dev/null)
if [ -z "$PROXY_RUNNING" ]; then
    echo -e "${CYAN}Setting up nginx-proxy (one-time, routes *.localhost domains)...${NC}"
    docker network create nginx-proxy-network 2>/dev/null || true
    docker run -d \
        --name nginx-proxy \
        --restart unless-stopped \
        -p 80:80 \
        --network nginx-proxy-network \
        -v /var/run/docker.sock:/tmp/docker.sock:ro \
        jwilder/nginx-proxy >/dev/null 2>&1
    if [ $? -ne 0 ]; then
        echo -e "${RED}Failed to start nginx-proxy. Is port 80 in use?${NC}"
        exit 1
    fi
    echo -e "${GREEN}âœ“ nginx-proxy started on port 80${NC}"
else
    echo -e "${GREEN}âœ“ nginx-proxy is already running${NC}"
fi

SITE_URL="http://${SITE_NAME}.localhost"

# --- 11. Create docker-compose.yml ---
cat > docker-compose.yml <<'COMPOSEFILE'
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
COMPOSEFILE

echo -e "${GREEN}âœ“ Created docker-compose.yml${NC}"

# --- 12. Pull latest images and start containers ---
echo ""
echo -e "${CYAN}Pulling latest WordPress and MySQL images...${NC}"

docker compose pull 2>/dev/null

echo -e "${CYAN}Starting containers...${NC}"
echo -e "${CYAN}(This may take a few minutes on first run)${NC}"
echo ""

docker compose up -d

# --- 13. Wait for WordPress install page to be ready ---
echo ""
echo -e "${CYAN}Waiting for WordPress to be ready...${NC}"

MAX_ATTEMPTS=60
ATTEMPT=0
WP_READY=false
while [ $ATTEMPT -lt $MAX_ATTEMPTS ]; do
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -H "Host: ${SITE_NAME}.localhost" "http://localhost/wp-admin/install.php" 2>/dev/null || echo "000")
    if [ "$HTTP_CODE" = "200" ]; then
        WP_READY=true
        break
    fi
    ATTEMPT=$((ATTEMPT + 1))
    echo -n "."
    sleep 2
done
echo ""

if [ "$WP_READY" = false ]; then
    echo -e "${RED}WordPress did not become ready in time.${NC}"
    echo "Check logs with: docker compose logs"
    exit 1
fi

# --- 14. Auto-complete WordPress installation ---
echo -e "${CYAN}Running WordPress setup wizard automatically...${NC}"

INSTALL_ATTEMPTS=0
INSTALL_SUCCESS=false
while [ $INSTALL_ATTEMPTS -lt 5 ]; do
    RESPONSE=$(curl -s -w "\n%{http_code}" \
        -H "Host: ${SITE_NAME}.localhost" \
        -X POST "http://localhost/wp-admin/install.php?step=2" \
        -d "weblog_title=$(echo "$SITE_TITLE" | sed 's/ /+/g')&user_name=${WP_USER}&admin_password=${WP_PASSWORD}&admin_password2=${WP_PASSWORD}&admin_email=${WP_EMAIL}&blog_public=0&pw_weak=1" \
        2>/dev/null)

    if echo "$RESPONSE" | grep -qi "Success\|wp-login\|already installed\|log-in\|login"; then
        INSTALL_SUCCESS=true
        break
    fi
    INSTALL_ATTEMPTS=$((INSTALL_ATTEMPTS + 1))
    sleep 3
done

if [ "$INSTALL_SUCCESS" = false ]; then
    echo -e "${YELLOW}  Auto-setup could not be confirmed. You may need to finish setup at:${NC}"
    echo "  ${SITE_URL}/wp-admin/install.php"
else
    echo -e "${GREEN}âœ“ WordPress installed and configured!${NC}"
fi

# --- 15. Set site URL in the database ---
echo -e "${CYAN}Setting site URL to ${SITE_URL}...${NC}"

URL_ATTEMPTS=0
URL_SUCCESS=false
while [ $URL_ATTEMPTS -lt 5 ]; do
    docker exec "${SITE_NAME}-db" mysql -u root "-p${DB_ROOT_PASSWORD}" "${DB_NAME}" \
        -e "UPDATE wp_options SET option_value='${SITE_URL}' WHERE option_name IN ('siteurl','home');" 2>/dev/null
    if [ $? -eq 0 ]; then
        URL_SUCCESS=true
        break
    fi
    URL_ATTEMPTS=$((URL_ATTEMPTS + 1))
    sleep 2
done

if [ "$URL_SUCCESS" = true ]; then
    echo -e "${GREEN}âœ“ Site URL configured!${NC}"
else
    echo -e "${YELLOW}  Could not set .localhost URL automatically.${NC}"
fi

# --- 16. Print results ---
echo ""
echo -e "${GREEN}${BOLD}========================================${NC}"
echo -e "${GREEN}${BOLD}  Your WordPress site is live!${NC}"
echo -e "${GREEN}${BOLD}========================================${NC}"
echo ""
echo -e "${BOLD}  Site URL:${NC}       ${CYAN}${SITE_URL}${NC}"
echo -e "${BOLD}  Admin panel:${NC}    ${CYAN}${SITE_URL}/wp-admin${NC}"
echo ""
echo -e "${BOLD}  Admin login:${NC}"
echo -e "    Username:     ${WP_USER}"
echo -e "    Password:     ${WP_PASSWORD}"
echo -e "    Email:        ${WP_EMAIL}"
echo ""
echo -e "${BOLD}  Database credentials (saved in sites/${SITE_NAME}/.env):${NC}"
echo -e "    DB Name:      ${DB_NAME}"
echo -e "    DB User:      ${DB_USER}"
echo -e "    DB Password:  ${DB_PASSWORD}"
echo ""
echo -e "${BOLD}  Useful Commands:${NC}"
echo -e "    Stop site:     ${CYAN}cd sites/${SITE_NAME} && docker compose down${NC}"
echo -e "    Start site:    ${CYAN}cd sites/${SITE_NAME} && docker compose up -d${NC}"
echo -e "    Delete site:   ${CYAN}bash mac/delete-wp-site.sh${NC}"
echo ""
echo -e "${YELLOW}  Search engine indexing is disabled (Settings > Reading to change)${NC}"
echo -e "${YELLOW}  Use Chrome or Edge for best .localhost support${NC}"
echo ""
