# LIS GitOps Repository
**LIS (Laboratory Information System) & Middleware — Infrastructure as Code**

## 📁 Project Structure

```
lis-gitops/
├── .gitlab-ci.yml                   # CI/CD Pipeline (Test → Build → Deploy)
├── docker-compose.yml               # Local Dev & Hospital Standalone
├── .env.dev                         # DEV environment variables
├── .env.production.template         # Production template (fill in before deploy)
│
├── helm/
│   └── lis-chart/                   # Helm Chart — core of all K8s manifests
│       ├── Chart.yaml               # Chart metadata & dependencies
│       ├── values.yaml              # Base defaults
│       ├── values-dev.yaml          # DEV overrides
│       ├── values-sit.yaml          # SIT overrides
│       ├── values-uat.yaml          # UAT overrides
│       ├── values-production.yaml   # PROD overrides (HA, strict security)
│       └── templates/
│           ├── _helpers.tpl                 # Shared template helpers
│           ├── islim-core-deployment.yaml   # Core service + HPA
│           └── core-resources.yaml          # ConfigMap, Services, NetPol, PDB, CronJob
│
├── kustomize/
│   ├── base/                        # Base Kustomization (shared across envs)
│   │   ├── kustomization.yaml
│   │   └── namespace.yaml           # Namespace + ServiceAccount + RBAC
│   └── overlays/
│       ├── dev/kustomization.yaml   # Auto-sync, debug enabled
│       ├── sit/kustomization.yaml   # Auto-sync, integration testing
│       ├── uat/kustomization.yaml   # Manual sync, RC tags
│       └── production/kustomization.yaml  # Manual sync only, strict
│
├── argocd/
│   ├── projects/
│   │   └── lis-project.yaml         # AppProject: roles, sync windows, destinations
│   ├── applications/
│   │   └── lis-all-envs.yaml        # Individual Application per env
│   └── appsets/
│       └── lis-appset.yaml          # ApplicationSet: generates all envs automatically
│
├── config/
│   ├── rabbitmq/
│   │   └── definitions.json         # Pre-configured exchanges, queues, bindings
│   ├── nginx/                       # Nginx reverse proxy config
│   ├── prometheus/                  # Metrics + Alert rules
│   └── grafana/                     # Dashboard provisioning
│
└── scripts/
    ├── hospital-install.sh          # One-click install for hospitals
    └── deploy.sh                    # Manual deploy/rollback helper
```

## 🚀 Quick Start

### 1. Local Development
```bash
cp .env.dev .env
docker compose up -d
# UI: http://localhost
# RabbitMQ: http://localhost:15672
# Grafana: http://localhost:3000
```

### 2. Hospital Standalone
```bash
cp .env.production.template .env.hospital
# Edit .env.hospital with hospital-specific values
sudo bash scripts/hospital-install.sh
```

### 3. Deploy to Environment (via ArgoCD)
```bash
# Dev: Auto-sync (pushes to git triggers deploy)
git push origin main

# SIT: Auto-sync after integration tests
# (Handled by GitLab CI)

# UAT: Manual trigger in GitLab CI
# Click "Deploy to UAT" in pipeline

# Production: Manual + protected tag
git tag 1.0.0
git push origin 1.0.0
# Click "Deploy to Production" in pipeline (requires DevOps approval)
```

## 🔄 Environment Promotion Flow

```
Code Push → main
    │
    ▼
GitLab CI
    ├── Lint + Test + SAST
    ├── Build Docker Images → ECR
    └── Update Kustomize (dev tags)
            │
            ▼ (ArgoCD auto-sync)
        DEV (lis-dev.internal.company.com)
            │
            ▼ (Integration Tests pass)
        SIT (lis-sit.internal.company.com)
            │
            ▼ (Manual: git tag X.Y.Z-rcN)
        UAT (lis-uat.company.com)
            │
            ▼ (Manual: git tag X.Y.Z + DevOps approval)
        PRODUCTION (lis.company.com)
```

## 🔐 Secret Management

| Environment | Method |
|-------------|--------|
| DEV | `.env.dev` file (non-sensitive) |
| SIT | GitLab CI/CD Variables (masked) |
| UAT | GitLab CI/CD Variables + AWS Secrets Manager |
| Production | AWS Secrets Manager + K8s External Secrets Operator |
| Hospital | `.env.hospital` file (hospital manages) |

## 📋 Environment Comparison

| Feature | DEV | SIT | UAT | Production |
|---------|-----|-----|-----|------------|
| Auto Sync | ✅ | ✅ | ❌ | ❌ |
| Replicas | 1 | 2 | 2 | 3+ |
| HPA | ❌ | ❌ | ✅ | ✅ |
| Network Policy | ❌ | ✅ | ✅ | ✅ |
| PDB | ❌ | ❌ | ✅ | ✅ |
| Swagger UI | ✅ | ✅ | ❌ | ❌ |
| Log Level | DEBUG | INFO | WARNING | ERROR |
| RabbitMQ | Single | Single | Cluster | Cluster |
| Sync Window | Any | Any | Business hours | 08:00-22:00 weekdays |
| Image Tags | `dev-*` | `sit-*` | `X.Y.Z-rcN` | `X.Y.Z` |

## 🛠️ Required GitLab CI Variables

Set these in **GitLab → Settings → CI/CD → Variables**:

```
AWS_ACCESS_KEY_ID          # AWS credentials for ECR push
AWS_SECRET_ACCESS_KEY
AWS_REGION                 = ap-southeast-1
ARGOCD_TOKEN               # ArgoCD API token (masked)
ARGOCD_SERVER              = argocd.company.com
GITOPS_TOKEN               # GitLab token for gitops repo push (masked)
ECR_REGISTRY               = 123456789.dkr.ecr.ap-southeast-1.amazonaws.com
```
