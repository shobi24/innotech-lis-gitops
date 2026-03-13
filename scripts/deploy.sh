#!/bin/bash
# =============================================================================
# scripts/deploy.sh — Deployment Helper Script
# Usage:
#   ./deploy.sh dev                          # Deploy to dev (latest)
#   ./deploy.sh sit 1.0.0-sit-abc123        # Deploy to SIT with tag
#   ./deploy.sh uat 1.0.0-rc1               # Deploy to UAT (RC)
#   ./deploy.sh production 1.0.0             # Deploy to Production (requires approval)
#   ./deploy.sh rollback production 1.0.0-rc1  # Rollback production
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log() { echo -e "${BLUE}[DEPLOY]${NC} $1"; }
ok()  { echo -e "${GREEN}[OK]${NC} $1"; }
warn(){ echo -e "${YELLOW}[WARN]${NC} $1"; }
err() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

ARGOCD_SERVER="${ARGOCD_SERVER:-argocd.company.com}"
ARGOCD_TOKEN="${ARGOCD_TOKEN:-}"
GITOPS_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Required tools check
for tool in kubectl argocd kustomize git; do
    command -v "$tool" &>/dev/null || err "$tool not found in PATH"
done

COMMAND="${1:-help}"
ENVIRONMENT="${2:-}"
IMAGE_TAG="${3:-}"

deploy_env() {
    local env="$1"
    local tag="${2:-}"
    local app_name="lis-${env}"

    log "Starting deployment to $env environment..."

    # Production: Extra confirmation
    if [ "$env" = "production" ]; then
        warn "⚠️  You are about to deploy to PRODUCTION!"
        warn "   Tag: ${tag}"
        read -r -p "Type 'yes' to confirm: " CONFIRM
        [ "$CONFIRM" = "yes" ] || err "Deployment cancelled"
    fi

    # Update kustomize manifests
    if [ -n "$tag" ]; then
        log "Updating image tags to: $tag"
        cd "$GITOPS_DIR/kustomize/overlays/$env"

        kustomize edit set image \
            "islim/core=$(get_ecr_image core):${tag}" \
            "islim/gateway=$(get_ecr_image gateway):${tag}" \
            "islim/ui=$(get_ecr_image ui):${tag}"

        git add kustomization.yaml
        git commit -m "deploy(${env}): update to ${tag}" || log "No changes to commit"
        git push origin main
        cd "$GITOPS_DIR"
    fi

    # Trigger ArgoCD sync
    log "Triggering ArgoCD sync for $app_name..."
    argocd app sync "$app_name" \
        --server "$ARGOCD_SERVER" \
        --auth-token "$ARGOCD_TOKEN" \
        --timeout 600 \
        --prune

    # Wait for health
    log "Waiting for $app_name to be healthy..."
    argocd app wait "$app_name" \
        --server "$ARGOCD_SERVER" \
        --auth-token "$ARGOCD_TOKEN" \
        --health \
        --timeout 600

    ok "✅ Deployment to $env complete! Tag: ${tag:-latest}"
}

rollback_env() {
    local env="$1"
    local target_revision="${2:-}"
    local app_name="lis-${env}"

    warn "Rolling back $app_name to revision: ${target_revision:-previous}"

    if [ "$env" = "production" ]; then
        read -r -p "⚠️  Rollback PRODUCTION? Type 'rollback' to confirm: " CONFIRM
        [ "$CONFIRM" = "rollback" ] || err "Rollback cancelled"
    fi

    if [ -n "$target_revision" ]; then
        argocd app rollback "$app_name" "$target_revision" \
            --server "$ARGOCD_SERVER" \
            --auth-token "$ARGOCD_TOKEN"
    else
        # Rollback to previous
        argocd app rollback "$app_name" \
            --server "$ARGOCD_SERVER" \
            --auth-token "$ARGOCD_TOKEN"
    fi

    argocd app wait "$app_name" \
        --server "$ARGOCD_SERVER" \
        --auth-token "$ARGOCD_TOKEN" \
        --health \
        --timeout 300

    ok "✅ Rollback complete for $env"
}

status_all() {
    log "LIS Deployment Status:"
    echo ""
    for env in dev sit uat production; do
        STATUS=$(argocd app get "lis-${env}" \
            --server "$ARGOCD_SERVER" \
            --auth-token "$ARGOCD_TOKEN" \
            --output json 2>/dev/null | jq -r '.status.health.status // "UNKNOWN"')
        SYNC=$(argocd app get "lis-${env}" \
            --server "$ARGOCD_SERVER" \
            --auth-token "$ARGOCD_TOKEN" \
            --output json 2>/dev/null | jq -r '.status.sync.status // "UNKNOWN"')
        printf "  %-12s Health: %-10s Sync: %s\n" "$env" "$STATUS" "$SYNC"
    done
}

get_ecr_image() {
    echo "123456789.dkr.ecr.ap-southeast-1.amazonaws.com/islim/$1"
}

# Subcommand routing
case "$COMMAND" in
    deploy)
        [ -n "$ENVIRONMENT" ] || err "Usage: $0 deploy <env> [tag]"
        deploy_env "$ENVIRONMENT" "$IMAGE_TAG"
        ;;
    rollback)
        [ -n "$ENVIRONMENT" ] || err "Usage: $0 rollback <env> [revision]"
        rollback_env "$ENVIRONMENT" "$IMAGE_TAG"
        ;;
    status)
        status_all
        ;;
    help|*)
        echo "Usage:"
        echo "  $0 deploy <dev|sit|uat|production> [image-tag]"
        echo "  $0 rollback <dev|sit|uat|production> [revision]"
        echo "  $0 status"
        ;;
esac
