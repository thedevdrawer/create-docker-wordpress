#!/bin/bash

# ============================================================
#  Delete a Docker WordPress Site
#  Usage: bash delete-wp-site.sh
# ============================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
GRAY='\033[0;90m'
NC='\033[0m'

echo ""
echo -e "${CYAN}${BOLD}========================================${NC}"
echo -e "${CYAN}${BOLD}  Docker WordPress Site Remover${NC}"
echo -e "${CYAN}${BOLD}========================================${NC}"
echo ""

# --- Resolve sites directory ---
SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SITES_DIR="$SCRIPT_DIR/sites"

if [ ! -d "$SITES_DIR" ]; then
    echo -e "${YELLOW}No sites folder found.${NC}"
    exit 0
fi

# --- List existing sites ---
SITES=()
for dir in "$SITES_DIR"/*/; do
    dir="$(basename "${dir%/}")"
    if [ -f "$SITES_DIR/$dir/docker-compose.yml" ]; then
        SITES+=("$dir")
    fi
done

if [ ${#SITES[@]} -eq 0 ]; then
    echo -e "${YELLOW}No WordPress sites found in this folder.${NC}"
    exit 0
fi

echo "Found sites:"
for i in "${!SITES[@]}"; do
    SITE="${SITES[$i]}"
    NUM=$((i + 1))
    RUNNING=$(docker ps --filter "name=${SITE}-wordpress" --format "{{.Names}}" 2>/dev/null)
    if [ -n "$RUNNING" ]; then
        echo -e "  ${NUM}) ${SITE} ${GREEN}(running)${NC}"
    else
        echo -e "  ${NUM}) ${SITE} ${GRAY}(stopped)${NC}"
    fi
done
echo ""

# --- Ask which site to delete ---
while true; do
    read -p "Enter the site name or number to delete (or 'q' to quit): " CHOICE

    if [ "$CHOICE" = "q" ]; then exit 0; fi

    # Check if they entered a number
    if [[ "$CHOICE" =~ ^[0-9]+$ ]]; then
        IDX=$((CHOICE - 1))
        if [ $IDX -ge 0 ] && [ $IDX -lt ${#SITES[@]} ]; then
            SITE_NAME="${SITES[$IDX]}"
            break
        else
            echo -e "${RED}Invalid number. Try again.${NC}"
        fi
    else
        FOUND=false
        for s in "${SITES[@]}"; do
            if [ "$s" = "$CHOICE" ]; then
                SITE_NAME="$CHOICE"
                FOUND=true
                break
            fi
        done
        if [ "$FOUND" = true ]; then
            break
        else
            echo -e "${RED}Site '$CHOICE' not found. Try again.${NC}"
        fi
    fi
done

# --- Confirm deletion ---
echo ""
echo -e "${RED}WARNING: This will permanently delete:${NC}"
echo "  - All WordPress files and content"
echo "  - The MySQL database and all data"
echo "  - The ${SITE_NAME}/ folder"
echo ""
read -p "Type '${SITE_NAME}' to confirm deletion: " CONFIRM

if [ "$CONFIRM" != "$SITE_NAME" ]; then
    echo -e "${YELLOW}Cancelled.${NC}"
    exit 0
fi

echo ""

# --- Stop and remove containers + volumes ---
cd "$SITES_DIR/$SITE_NAME"

echo -e "${CYAN}Stopping containers...${NC}"
docker compose down -v 2>/dev/null
echo -e "${GREEN}âœ“ Containers and volumes removed${NC}"

cd "$SITES_DIR"

# --- Remove the folder ---
echo -e "${CYAN}Deleting folder sites/${SITE_NAME}/...${NC}"
rm -rf "$SITES_DIR/$SITE_NAME"
echo -e "${GREEN}âœ“ Folder deleted${NC}"

echo ""
echo -e "${GREEN}${BOLD}========================================${NC}"
echo -e "${GREEN}${BOLD}  ${SITE_NAME} has been deleted${NC}"
echo -e "${GREEN}${BOLD}========================================${NC}"
echo ""
