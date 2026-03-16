#!/bin/bash
################################################################################
# deploy-cloudrun.sh - Google Cloud Run Deployment Script
#
# This script deploys the Symfony application to Google Cloud Run.
#
# Usage:
#   ./bin/deploy-cloudrun.sh [OPTIONS]
#
# Options:
#   --project    GCP Project ID (required)
#   --region     GCP Region (default: us-central1)
#   --service    Service name (default: symfony-app)
#   --sql        Cloud SQL instance connection name
#   --memory     Memory limit (default: 512Mi)
#   --cpu        CPU limit (default: 1)
#   --min        Minimum instances (default: 0)
#   --max        Maximum instances (default: 10)
#
# Example:
#   ./bin/deploy-cloudrun.sh \
#     --project my-gcp-project \
#     --region us-central1 \
#     --service symfony-app \
#     --sql my-project:us-central1:postgres-instance
#
# Prerequisites:
#   - gcloud CLI installed and authenticated
#   - Cloud Run API enabled
#   - Cloud SQL instance created (if using database)
#   - Artifact Registry or Container Registry configured
#
# Author: Simplisti
# Date: 2026-03-03
################################################################################

set -e  # Exit on error
set -u  # Treat unset variables as error

# Default configuration
PROJECT_ID=""
REGION="us-central1"
SERVICE_NAME="symfony-app"
CLOUD_SQL_INSTANCE=""
MEMORY="512Mi"
CPU="1"
MIN_INSTANCES="0"
MAX_INSTANCES="10"
TIMEOUT="300"
CONCURRENCY="80"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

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

show_usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Deploy Symfony application to Google Cloud Run

OPTIONS:
    --project PROJECT_ID        GCP Project ID (required)
    --region REGION            GCP Region (default: us-central1)
    --service SERVICE_NAME     Service name (default: symfony-app)
    --sql INSTANCE_NAME        Cloud SQL connection name
    --memory MEMORY            Memory limit (default: 512Mi)
    --cpu CPU                  CPU limit (default: 1)
    --min MIN_INSTANCES        Minimum instances (default: 0)
    --max MAX_INSTANCES        Maximum instances (default: 10)
    --help                     Show this help message

EXAMPLE:
    $0 --project my-project --region us-central1 --sql my-project:us-central1:db

EOF
}

# Parse command line arguments
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --project)
                PROJECT_ID="$2"
                shift 2
                ;;
            --region)
                REGION="$2"
                shift 2
                ;;
            --service)
                SERVICE_NAME="$2"
                shift 2
                ;;
            --sql)
                CLOUD_SQL_INSTANCE="$2"
                shift 2
                ;;
            --memory)
                MEMORY="$2"
                shift 2
                ;;
            --cpu)
                CPU="$2"
                shift 2
                ;;
            --min)
                MIN_INSTANCES="$2"
                shift 2
                ;;
            --max)
                MAX_INSTANCES="$2"
                shift 2
                ;;
            --help)
                show_usage
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                show_usage
                exit 1
                ;;
        esac
    done
    
    # Validate required arguments
    if [ -z "$PROJECT_ID" ]; then
        log_error "Project ID is required! Use --project flag."
        show_usage
        exit 1
    fi
}

# Check if gcloud CLI is installed
check_gcloud() {
    log_step "Checking gcloud CLI installation..."
    
    if ! command -v gcloud &> /dev/null; then
        log_error "gcloud CLI is not installed."
        echo "Install it from: https://cloud.google.com/sdk/docs/install"
        exit 1
    fi
    
    log_info "gcloud CLI $(gcloud version | head -1 | cut -d' ' -f4) is installed"
}

# Check authentication
check_auth() {
    log_step "Checking authentication..."
    
    if ! gcloud auth list --filter=status:ACTIVE --format="value(account)" &> /dev/null; then
        log_error "Not authenticated with gcloud."
        echo "Run: gcloud auth login"
        exit 1
    fi
    
    local account=$(gcloud auth list --filter=status:ACTIVE --format="value(account)" | head -1)
    log_info "Authenticated as: $account"
}

# Set GCP project
set_project() {
    log_step "Setting GCP project..."
    
    gcloud config set project "$PROJECT_ID"
    log_info "Project set to: $PROJECT_ID"
}

# Enable required APIs
enable_apis() {
    log_step "Enabling required APIs..."
    
    local apis=(
        "run.googleapis.com"
        "cloudbuild.googleapis.com"
        "artifactregistry.googleapis.com"
    )
    
    for api in "${apis[@]}"; do
        if gcloud services list --enabled --filter="name:$api" --format="value(name)" | grep -q "$api"; then
            log_info "$api is already enabled"
        else
            log_info "Enabling $api..."
            gcloud services enable "$api" --project="$PROJECT_ID"
        fi
    done
}

# Generate APP_SECRET if not set
generate_app_secret() {
    if [ -z "${APP_SECRET:-}" ]; then
        APP_SECRET=$(openssl rand -hex 32)
        log_info "Generated APP_SECRET"
    fi
}

# Build environment variables
build_env_vars() {
    log_step "Building environment variables..."
    
    ENV_VARS="APP_ENV=prod,APP_DEBUG=0"
    
    # Add APP_SECRET
    generate_app_secret
    ENV_VARS="$ENV_VARS,APP_SECRET=$APP_SECRET"
    
    # Add database URL if Cloud SQL instance is provided
    if [ -n "$CLOUD_SQL_INSTANCE" ]; then
        # Note: In production, you should use Secret Manager for DB credentials
        log_warn "Database credentials should be stored in Secret Manager!"
        ENV_VARS="$ENV_VARS,DATABASE_URL=postgresql://app:CHANGE_ME@/app?host=/cloudsql/$CLOUD_SQL_INSTANCE"
    fi
    
    log_info "Environment variables configured"
}

# Deploy to Cloud Run
deploy_to_cloudrun() {
    log_step "Deploying to Cloud Run..."
    
    local deploy_cmd=(
        gcloud run deploy "$SERVICE_NAME"
        --source .
        --platform managed
        --region "$REGION"
        --project "$PROJECT_ID"
        --allow-unauthenticated
        --port 8080
        --memory "$MEMORY"
        --cpu "$CPU"
        --min-instances "$MIN_INSTANCES"
        --max-instances "$MAX_INSTANCES"
        --timeout "$TIMEOUT"
        --concurrency "$CONCURRENCY"
        --set-env-vars "$ENV_VARS"
    )
    
    # Add Cloud SQL connection if provided
    if [ -n "$CLOUD_SQL_INSTANCE" ]; then
        deploy_cmd+=(--add-cloudsql-instances "$CLOUD_SQL_INSTANCE")
    fi
    
    # Execute deployment
    "${deploy_cmd[@]}"
    
    log_info "Deployment initiated"
}

# Get service URL
get_service_url() {
    log_step "Retrieving service URL..."
    
    SERVICE_URL=$(gcloud run services describe "$SERVICE_NAME" \
        --region "$REGION" \
        --project "$PROJECT_ID" \
        --format="value(status.url)")
    
    log_info "Service URL: $SERVICE_URL"
}

# Run database migrations
run_migrations() {
    if [ -n "$CLOUD_SQL_INSTANCE" ]; then
        log_step "Running database migrations..."
        log_warn "Migrations should be run manually or via Cloud Build"
        log_info "To run migrations:"
        echo "  gcloud run jobs create symfony-migrate \\"
        echo "    --image gcr.io/$PROJECT_ID/$SERVICE_NAME \\"
        echo "    --region $REGION \\"
        echo "    --command php \\"
        echo "    --args 'bin/console,doctrine:migrations:migrate,--no-interaction'"
    fi
}

# Perform health check
health_check() {
    log_step "Performing health check..."
    
    if [ -z "${SERVICE_URL:-}" ]; then
        log_warn "Service URL not available, skipping health check"
        return 0
    fi
    
    local max_attempts=10
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if curl -f -s "$SERVICE_URL" &>/dev/null; then
            log_info "✅ Application is healthy!"
            return 0
        fi
        
        echo -n "."
        sleep 3
        attempt=$((attempt + 1))
    done
    
    echo ""
    log_warn "Health check timed out, but deployment may still be successful"
    return 0
}

# Show deployment summary
show_summary() {
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo "  Cloud Run Deployment Summary"
    echo "═══════════════════════════════════════════════════════════════"
    echo ""
    echo "Service Name:      $SERVICE_NAME"
    echo "Project ID:        $PROJECT_ID"
    echo "Region:            $REGION"
    echo "Service URL:       ${SERVICE_URL:-Not available yet}"
    echo "Memory:            $MEMORY"
    echo "CPU:               $CPU"
    echo "Min Instances:     $MIN_INSTANCES"
    echo "Max Instances:     $MAX_INSTANCES"
    
    if [ -n "$CLOUD_SQL_INSTANCE" ]; then
        echo "Cloud SQL:         $CLOUD_SQL_INSTANCE"
    fi
    
    echo ""
    echo "View logs:"
    echo "  gcloud run services logs read $SERVICE_NAME --region $REGION"
    echo ""
    echo "Update service:"
    echo "  gcloud run services update $SERVICE_NAME --region $REGION"
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
}

################################################################################
# Main Deployment Flow
################################################################################

main() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║  Symfony Application Deployment - Google Cloud Run            ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    # Parse arguments
    parse_args "$@"
    
    # Pre-deployment checks
    check_gcloud
    check_auth
    set_project
    enable_apis
    
    # Build configuration
    build_env_vars
    
    # Confirm deployment
    echo ""
    log_warn "You are about to deploy to Cloud Run:"
    echo "  Project: $PROJECT_ID"
    echo "  Region:  $REGION"
    echo "  Service: $SERVICE_NAME"
    echo ""
    read -p "Continue with deployment? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_warn "Deployment cancelled by user"
        exit 0
    fi
    
    # Deploy
    deploy_to_cloudrun
    get_service_url
    health_check
    run_migrations
    
    # Show summary
    show_summary
    
    log_info "✅ Cloud Run deployment completed!"
}

# Run main function
main "$@"

