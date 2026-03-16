#!/bin/bash
################################################################################
# deploy.sh - Bare Metal / VPS / Dedicated Server Deployment Script
#
# This script deploys the Symfony application to a bare metal server, VPS,
# or dedicated server using Docker Compose.
#
# Usage:
#   ./bin/deploy.sh [production|staging]
#
# Requirements:
#   - Docker and Docker Compose installed on the server
#   - docker-compose.prod.yml configured
#   - .env.production file with production settings
#
# Author: Simplisti
# Date: 2026-03-03
################################################################################

set -e  # Exit immediately if a command exits with a non-zero status
set -u  # Treat unset variables as an error

# Configuration
ENVIRONMENT="${1:-production}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
APP_NAME="symfony-app"
COMPOSE_FILE="docker-compose.prod.yml"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

################################################################################
# Helper Functions
################################################################################

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

# Check if Docker is installed and running
check_docker() {
    log_step "Checking Docker installation..."
    
    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed. Please install Docker first."
        echo "Visit: https://docs.docker.com/engine/install/"
        exit 1
    fi
    
    if ! docker info &> /dev/null; then
        log_error "Docker daemon is not running. Please start Docker."
        exit 1
    fi
    
    log_info "Docker $(docker --version) is installed and running"
}

# Check if Docker Compose is installed
check_docker_compose() {
    log_step "Checking Docker Compose installation..."
    
    if ! command -v docker compose &> /dev/null; then
        log_error "Docker Compose v2 is not installed."
        echo "Visit: https://docs.docker.com/compose/install/"
        exit 1
    fi
    
    log_info "Docker Compose $(docker compose version) is installed"
}

# Check if required files exist
check_required_files() {
    log_step "Checking required files..."
    
    if [ ! -f "$PROJECT_DIR/$COMPOSE_FILE" ]; then
        log_error "$COMPOSE_FILE not found in project directory!"
        echo "Please create $COMPOSE_FILE before deploying to production."
        exit 1
    fi
    
    if [ ! -f "$PROJECT_DIR/Dockerfile" ]; then
        log_error "Dockerfile not found!"
        exit 1
    fi
    
    log_info "All required files present"
}

# Load environment variables
load_env() {
    log_step "Loading environment variables..."
    
    local env_file="$PROJECT_DIR/.env.$ENVIRONMENT"
    
    if [ -f "$env_file" ]; then
        log_info "Loading environment from .env.$ENVIRONMENT"
        set -a  # Automatically export all variables
        source "$env_file"
        set +a
    else
        log_warn ".env.$ENVIRONMENT not found, using default values"
    fi
}

# Pull latest code from git repository
pull_code() {
    log_step "Pulling latest code..."
    
    if [ -d "$PROJECT_DIR/.git" ]; then
        cd "$PROJECT_DIR"
        
        # Get current branch
        local current_branch=$(git rev-parse --abbrev-ref HEAD)
        log_info "Current branch: $current_branch"
        
        # Pull latest changes
        git pull origin "$current_branch"
        
        # Show latest commit
        log_info "Latest commit: $(git log -1 --oneline)"
    else
        log_warn "Not a git repository, skipping code pull"
    fi
}

# Build production Docker image
build_image() {
    log_step "Building production Docker image..."
    
    cd "$PROJECT_DIR"
    
    docker build \
        --target prod \
        --tag "$APP_NAME:$ENVIRONMENT" \
        --tag "$APP_NAME:latest" \
        --build-arg APP_ENV="$ENVIRONMENT" \
        --progress=plain \
        .
    
    log_info "Docker image built successfully: $APP_NAME:$ENVIRONMENT"
}

# Create database backup
backup_database() {
    log_step "Creating database backup..."
    
    local backup_dir="$PROJECT_DIR/backups"
    mkdir -p "$backup_dir"
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local backup_file="$backup_dir/db_backup_${timestamp}.sql"
    
    # Check if database container is running
    if docker compose -f "$COMPOSE_FILE" ps db 2>/dev/null | grep -q "Up"; then
        docker compose -f "$COMPOSE_FILE" exec -T db \
            pg_dump -U app app > "$backup_file" 2>/dev/null || {
            log_warn "Database backup failed (container may not be ready yet)"
            return 1
        }
        
        log_info "Database backup created: $backup_file"
        
        # Compress old backups (older than 1 day)
        find "$backup_dir" -name "db_backup_*.sql" -mtime +1 -exec gzip {} \;
        
        # Keep only last 30 backups
        ls -t "$backup_dir"/db_backup_*.sql* 2>/dev/null | tail -n +31 | xargs -r rm
        
        log_info "Old backups cleaned up"
    else
        log_warn "Database container not running, skipping backup"
        return 1
    fi
}

# Stop existing containers
stop_containers() {
    log_step "Stopping existing containers..."
    
    cd "$PROJECT_DIR"
    
    docker compose -f "$COMPOSE_FILE" down || log_warn "No containers to stop"
    
    log_info "Containers stopped"
}

# Start containers with production configuration
start_containers() {
    log_step "Starting production containers..."
    
    cd "$PROJECT_DIR"
    
    docker compose -f "$COMPOSE_FILE" up -d --build
    
    log_info "Containers started successfully"
}

# Run database migrations
run_migrations() {
    log_step "Running database migrations..."
    
    # Wait for database to be ready
    sleep 5
    
    docker compose -f "$COMPOSE_FILE" exec -T app \
        php bin/console doctrine:migrations:migrate --no-interaction --allow-no-migration \
        || log_warn "Migrations failed or no migrations to run"
    
    log_info "Migrations completed"
}

# Clear and warm up Symfony cache
clear_cache() {
    log_step "Clearing and warming up cache..."
    
    docker compose -f "$COMPOSE_FILE" exec -T app \
        php bin/console cache:clear --env=prod --no-debug
    
    docker compose -f "$COMPOSE_FILE" exec -T app \
        php bin/console cache:warmup --env=prod --no-debug
    
    log_info "Cache operations completed"
}

# Perform application health check
health_check() {
    log_step "Performing health check..."
    
    local max_attempts=30
    local attempt=1
    local health_url="http://localhost:8080"
    
    while [ $attempt -le $max_attempts ]; do
        if curl -f -s "$health_url" &>/dev/null; then
            log_info "✅ Application is healthy and responding!"
            return 0
        fi
        
        echo -n "."
        sleep 2
        attempt=$((attempt + 1))
    done
    
    echo ""
    log_error "❌ Health check failed after $max_attempts attempts"
    log_error "Application may not be running correctly"
    return 1
}

# Display deployment information
show_deployment_info() {
    log_step "Deployment Information"
    
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo "  Deployment Status"
    echo "═══════════════════════════════════════════════════════════════"
    echo ""
    
    # Show running containers
    docker compose -f "$COMPOSE_FILE" ps
    
    echo ""
    echo "Application URL: http://localhost:8080"
    echo "Environment: $ENVIRONMENT"
    echo "Timestamp: $(date)"
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
}

# Rollback to previous version
rollback() {
    log_error "Deployment failed! Initiating rollback..."
    
    # Restore from backup if available
    local latest_backup=$(ls -t "$PROJECT_DIR/backups"/db_backup_*.sql 2>/dev/null | head -1)
    
    if [ -n "$latest_backup" ]; then
        log_info "Restoring database from: $latest_backup"
        docker compose -f "$COMPOSE_FILE" exec -T db \
            psql -U app -d app < "$latest_backup"
    fi
    
    log_info "Please check logs for errors: docker compose -f $COMPOSE_FILE logs"
}

################################################################################
# Main Deployment Flow
################################################################################

main() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║  Symfony Application Deployment - Bare Metal/VPS              ║"
    echo "║  Environment: $ENVIRONMENT                                     ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    # Pre-deployment checks
    check_docker
    check_docker_compose
    check_required_files
    load_env
    
    # Confirm deployment
    read -p "Deploy to $ENVIRONMENT environment? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_warn "Deployment cancelled by user"
        exit 0
    fi
    
    # Create backup before deployment
    backup_database || log_warn "Proceeding without backup..."
    
    # Deployment steps
    pull_code || log_warn "Code pull failed, continuing with local code..."
    build_image
    stop_containers
    start_containers
    
    # Wait for containers to initialize
    log_info "Waiting for containers to initialize..."
    sleep 10
    
    # Post-deployment tasks
    run_migrations
    clear_cache
    
    # Health check
    if health_check; then
        show_deployment_info
        log_info "✅ Deployment completed successfully!"
        exit 0
    else
        rollback
        log_error "❌ Deployment failed!"
        exit 1
    fi
}

# Trap errors and perform rollback
trap 'log_error "Deployment interrupted!"; rollback; exit 1' ERR INT TERM

# Run main function
main "$@"

