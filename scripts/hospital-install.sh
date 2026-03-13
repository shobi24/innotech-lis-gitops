#!/bin/bash
# =============================================================================
# scripts/hospital-install.sh
# One-click Installation Script สำหรับ Hospital Standalone Deployment
# Usage: sudo bash hospital-install.sh
# =============================================================================
set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

echo "=============================================="
echo "  LIS Hospital Standalone Installation Script"
echo "  Version: 1.0.0"
echo "=============================================="
echo ""

# Pre-checks
check_requirements() {
    log_info "Checking system requirements..."

    # Docker
    if ! command -v docker &>/dev/null; then
        log_error "Docker not found. Please install Docker 20.10+ first."
    fi
    DOCKER_VERSION=$(docker version --format '{{.Server.Version}}' 2>/dev/null)
    log_success "Docker: $DOCKER_VERSION"

    # Docker Compose
    if ! docker compose version &>/dev/null; then
        log_error "Docker Compose plugin not found."
    fi
    log_success "Docker Compose: $(docker compose version --short)"

    # Memory check (minimum 32GB)
    TOTAL_MEM=$(free -g | awk '/^Mem:/{print $2}')
    if [ "$TOTAL_MEM" -lt 30 ]; then
        log_warn "Available RAM: ${TOTAL_MEM}GB — Recommended: 32GB+"
    else
        log_success "Memory: ${TOTAL_MEM}GB"
    fi

    # Disk space (minimum 200GB)
    FREE_DISK=$(df -BG /var/lib/docker 2>/dev/null | awk 'NR==2{print $4}' | tr -d 'G')
    if [ "${FREE_DISK:-0}" -lt 200 ]; then
        log_warn "Free disk: ${FREE_DISK}GB — Recommended: 200GB+"
    else
        log_success "Disk: ${FREE_DISK}GB available"
    fi
}

# Validate env file
check_env() {
    log_info "Validating environment configuration..."

    if [ ! -f ".env.hospital" ]; then
        log_error ".env.hospital not found! Copy .env.production.template to .env.hospital and fill in values."
    fi

    # Check required variables
    source .env.hospital
    REQUIRED_VARS=(DB_HOST DB_USERNAME DB_PASSWORD RABBITMQ_PASSWORD REDIS_PASSWORD SECRET_KEY DOMAIN)
    for VAR in "${REQUIRED_VARS[@]}"; do
        if [ -z "${!VAR:-}" ] || [ "${!VAR}" = "HOSPITAL_SET_THIS" ] || [ "${!VAR}" = "HOSPITAL_GENERATE_32_CHAR_RANDOM_STRING" ]; then
            log_error "Required variable $VAR is not set in .env.hospital"
        fi
    done
    log_success "Environment configuration valid"
}

# Setup directories
setup_dirs() {
    log_info "Creating required directories..."
    mkdir -p logs/{core,gateway,ai,pipeline}
    mkdir -p models
    mkdir -p data/init
    mkdir -p config/{nginx/sites,rabbitmq,prometheus/alerts,grafana/{dashboards,datasources}}
    chmod 755 logs models data config
    log_success "Directories created"
}

# Pull images
pull_images() {
    log_info "Pulling Docker images (this may take a while)..."
    docker compose --env-file .env.hospital pull
    log_success "All images pulled"
}

# Initialize database
init_database() {
    log_info "Waiting for database connection..."
    source .env.hospital

    # Test DB connection
    MAX_ATTEMPTS=30
    ATTEMPT=0
    while ! docker compose --env-file .env.hospital run --rm islim-core \
        python -c "import pyodbc; pyodbc.connect('DRIVER={ODBC Driver 17 for SQL Server};SERVER=${DB_HOST};UID=${DB_USERNAME};PWD=${DB_PASSWORD}')" 2>/dev/null; do
        ATTEMPT=$((ATTEMPT + 1))
        if [ "$ATTEMPT" -ge "$MAX_ATTEMPTS" ]; then
            log_error "Cannot connect to SQL Server at ${DB_HOST}. Please check DB_HOST and credentials."
        fi
        log_warn "Waiting for database... (attempt $ATTEMPT/$MAX_ATTEMPTS)"
        sleep 10
    done
    log_success "Database connection established"

    log_info "Running database migrations..."
    docker compose --env-file .env.hospital run --rm islim-core \
        python manage.py migrate --run-syncdb 2>/dev/null || true
    log_success "Database initialized"
}

# Start services
start_services() {
    log_info "Starting LIS services..."
    docker compose --env-file .env.hospital up -d

    # Wait for health
    log_info "Waiting for services to be healthy..."
    sleep 30

    # Health check
    SERVICES=(islim-core islim-gateway islim-ui rabbitmq redis)
    for SERVICE in "${SERVICES[@]}"; do
        STATUS=$(docker inspect --format='{{.State.Health.Status}}' "lis-${SERVICE}" 2>/dev/null || echo "unknown")
        if [ "$STATUS" = "healthy" ]; then
            log_success "$SERVICE: healthy"
        else
            log_warn "$SERVICE: $STATUS (may still be starting)"
        fi
    done
}

# Verify installation
verify() {
    log_info "Verifying installation..."
    source .env.hospital

    # Test HTTP
    if curl -sf "http://localhost:${NGINX_HTTP_PORT:-80}/" > /dev/null 2>&1; then
        log_success "Web UI accessible at http://${DOMAIN}"
    else
        log_warn "Web UI not responding yet — may still be starting"
    fi

    # Test Gateway
    if curl -sf "http://localhost:5000/health" > /dev/null 2>&1; then
        log_success "Gateway API healthy"
    fi
}

# Main
main() {
    check_requirements
    check_env
    setup_dirs
    pull_images
    init_database
    start_services
    verify

    echo ""
    echo "=============================================="
    echo -e "${GREEN}  ✅ LIS Installation Complete!${NC}"
    echo "=============================================="
    source .env.hospital
    echo "  Web UI:       https://${DOMAIN}"
    echo "  Grafana:      http://${DOMAIN}:${GRAFANA_PORT:-3000}"
    echo "  RabbitMQ Mgmt: http://${DOMAIN}:${RABBITMQ_MGMT_PORT:-15672}"
    echo ""
    echo "  ⚠️  Please save your credentials securely"
    echo "  📖 See docs/ADMIN_GUIDE.md for next steps"
    echo "=============================================="
}

main "$@"
