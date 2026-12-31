#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════
# Velure Fashion Store — Setup Script
# Run: chmod +x setup.sh && ./setup.sh
# ═══════════════════════════════════════════════════════════════════

set -e

BOLD="\033[1m"
GREEN="\033[0;32m"
YELLOW="\033[1;33m"
CYAN="\033[0;36m"
RED="\033[0;31m"
RESET="\033[0m"

log()     { echo -e "${CYAN}▸ $1${RESET}"; }
success() { echo -e "${GREEN}✔ $1${RESET}"; }
warn()    { echo -e "${YELLOW}⚠ $1${RESET}"; }
error()   { echo -e "${RED}✖ $1${RESET}"; exit 1; }
header()  { echo -e "\n${BOLD}$1${RESET}\n$(printf '─%.0s' {1..50})"; }

# ── Banner ────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}╔══════════════════════════════════════╗${RESET}"
echo -e "${BOLD}║        VELURE FASHION STORE          ║${RESET}"
echo -e "${BOLD}║         Setup & Install              ║${RESET}"
echo -e "${BOLD}╚══════════════════════════════════════╝${RESET}"
echo ""

# ── Prerequisite checks ──────────────────────────────────────────
header "Checking Prerequisites"

check_cmd() {
  if command -v "$1" &>/dev/null; then
    success "$1 found ($(command $1 --version 2>&1 | head -1))"
  else
    error "$1 is required but not installed. Please install it first."
  fi
}

check_cmd node
check_cmd npm
check_cmd git

# Node version check (require 18+)
NODE_MAJOR=$(node -e "process.stdout.write(process.version.split('.')[0].replace('v',''))")
if [ "$NODE_MAJOR" -lt 18 ]; then
  error "Node.js 18+ is required. You have $(node --version). Please upgrade."
fi
success "Node.js version OK (v$NODE_MAJOR)"

# Optional: Docker
if command -v docker &>/dev/null; then
  success "Docker found — Docker Compose deployment available"
  HAS_DOCKER=true
else
  warn "Docker not found — you can still run locally without it"
  HAS_DOCKER=false
fi

# Optional: Stripe CLI
if command -v stripe &>/dev/null; then
  success "Stripe CLI found — webhook forwarding available"
  HAS_STRIPE=true
else
  warn "Stripe CLI not found — install from https://stripe.com/docs/stripe-cli to test webhooks locally"
  HAS_STRIPE=false
fi

# ── Environment setup ────────────────────────────────────────────
header "Environment Configuration"

if [ ! -f ".env" ]; then
  cp .env.example .env
  success "Created .env from .env.example"
else
  warn ".env already exists — skipping copy"
fi

# Generate JWT secrets automatically
log "Generating JWT secrets..."
JWT_SECRET=$(node -e "process.stdout.write(require('crypto').randomBytes(64).toString('hex'))")
JWT_REFRESH=$(node -e "process.stdout.write(require('crypto').randomBytes(64).toString('hex'))")

# Inject into .env (cross-platform sed)
if [[ "$OSTYPE" == "darwin"* ]]; then
  sed -i '' "s|your_super_secret_jwt_key_min_32_chars_long|$JWT_SECRET|g" .env
  sed -i '' "s|another_super_secret_refresh_key|$JWT_REFRESH|g" .env
else
  sed -i "s|your_super_secret_jwt_key_min_32_chars_long|$JWT_SECRET|g" .env
  sed -i "s|another_super_secret_refresh_key|$JWT_REFRESH|g" .env
fi
success "JWT secrets generated and written to .env"

echo ""
warn "ACTION REQUIRED — Open .env and fill in:"
echo "  • MONGO_URI          (MongoDB connection string)"
echo "  • STRIPE_SECRET_KEY  (from https://dashboard.stripe.com/apikeys)"
echo "  • STRIPE_WEBHOOK_SECRET  (from \`stripe listen\` output)"
echo "  • CLOUDINARY_CLOUD_NAME / API_KEY / API_SECRET"
echo "  • VITE_STRIPE_PUBLISHABLE_KEY"
echo "  • EMAIL_HOST / EMAIL_USER / EMAIL_PASS"
echo ""
read -p "Press ENTER when you've filled in .env to continue... " _

# ── Server install ───────────────────────────────────────────────
header "Installing Server Dependencies"
cd server
log "Running npm install in server/..."
npm install
success "Server dependencies installed"
cd ..

# ── Client install ───────────────────────────────────────────────
header "Installing Client Dependencies"
cd client
log "Running npm install in client/..."
npm install
success "Client dependencies installed"
cd ..

# ── Copy client .env ─────────────────────────────────────────────
if [ ! -f "client/.env" ]; then
  cat > client/.env << 'EOF'
VITE_API_URL=http://localhost:5000/api
VITE_STRIPE_PUBLISHABLE_KEY=pk_test_REPLACE_ME
EOF
  warn "Created client/.env — add your VITE_STRIPE_PUBLISHABLE_KEY"
fi

# ── Database seed ────────────────────────────────────────────────
header "Database Setup"

# Load MONGO_URI from .env
export $(grep -v '^#' .env | grep MONGO_URI | xargs)

if [ -n "$MONGO_URI" ] && [ "$MONGO_URI" != "mongodb://localhost:27017/fashion_store" ]; then
  log "Seeding database with sample products..."
  node server/scripts/seed-products.js && success "Database seeded" || warn "Seed skipped — check MONGO_URI and MongoDB connection"
else
  warn "Seed skipped — set MONGO_URI in .env first, then run: node server/scripts/seed-products.js"
fi

# ── Final summary ────────────────────────────────────────────────
header "Setup Complete!"

echo -e "${BOLD}To start development:${RESET}"
echo ""
echo -e "  ${CYAN}# Terminal 1 — API server${RESET}"
echo "  cd server && npm run dev"
echo ""
echo -e "  ${CYAN}# Terminal 2 — Stripe webhooks (requires Stripe CLI)${RESET}"
echo "  stripe listen --forward-to localhost:5000/api/payments/webhook"
echo ""
echo -e "  ${CYAN}# Terminal 3 — React client${RESET}"
echo "  cd client && npm run dev"
echo ""
echo -e "  ${CYAN}# Then open:${RESET} http://localhost:3000"
echo ""

if [ "$HAS_DOCKER" = true ]; then
  echo -e "${BOLD}Or run everything with Docker:${RESET}"
  echo "  docker compose up --build"
  echo ""
fi

echo -e "${BOLD}Admin credentials (after seeding):${RESET}"
echo "  Email:    admin@velure.com"
echo "  Password: Admin@12345"
echo ""
echo -e "${GREEN}${BOLD}Happy building! 🚀${RESET}"
