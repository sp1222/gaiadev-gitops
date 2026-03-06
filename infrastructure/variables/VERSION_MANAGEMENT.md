# Image & Chart Version Management

Complete setup for centralized, automated version management with GitHub Actions protection.

## 🎯 Overview

This project implements a **single source of truth** for all Docker image and Helm chart versions with:
- ✅ Centralized version management (`versions-values.yaml`) 
- ✅ Automated version updates via Renovate (both containers and charts)
- ✅ Helm-based template rendering with merged values
- ✅ GitHub Actions validation before merges
- ✅ Zero duplication across configuration files

## 📁 Architecture

```
infrastructure/variables/
├── versions-values.yaml          ← SINGLE SOURCE OF TRUTH
│                                   - All Docker image versions
│                                   - All Helm chart versions
│                                   - Maintained by Renovate
│
├── gotify-values.yaml            ← App-specific config only
├── vaultwarden-values.yaml       ← App-specific config only
├── uptime-kuma-values.yaml       ← App-specific config only
└── beszel-values.yaml            ← App-specific config only

management/
├── cert-manager.yaml             ← References versions-values.yaml
├── gotify.yaml                   ← References both value files
├── vaultwarden.yaml              ← References both value files
├── uptime-kuma.yaml              ← References both value files
└── beszel.yaml                   ← References both value files

renovate.json                      ← Monitors versions-values.yaml (Docker + Helm)

.github/workflows/
└── helm-validate.yml             ← CI/CD validation
```

## 📦 How It Works

### 1. **Single Versions File**
`infrastructure/variables/versions-values.yaml` contains all versions:

```yaml
# Docker container image versions
images:
  gotifyServer:
    repository: gotify/server
    tag: "2.9.1"

# Helm chart versions
charts:
  certManager:
    repository: https://charts.jetstack.io
    name: cert-manager
    version: "v1.14.0"
```

### 2. **Container Images**
ArgoCD Applications reference both files:

```yaml
spec:
  sources:
    - path: infrastructure/gotify
      helm:
        valueFiles:
          - ../variables/versions-values.yaml    # Shared versions
          - ../variables/gotify-values.yaml      # App-specific config
```

Deployment templates use Helm templating:

```yaml
containers:
  - name: gotify
    image: {{ .Values.images.gotifyServer.repository }}:{{ .Values.images.gotifyServer.tag }}
```

### 3. **Helm Chart Versions**
Chart versions are stored in the same `versions-values.yaml`:

```yaml
spec:
  sources:
    - repoURL: https://charts.jetstack.io
      chart: cert-manager
      targetRevision: v1.14.0  # Manual sync with versions-values.yaml
```

**Note:** The `targetRevision` must be manually kept in sync with the version in `versions-values.yaml`. GitHub Actions validates this on every PR.

### 4. **Renovate Automation**
`renovate.json` monitors both container images and Helm charts:

```json
{
  "customManagers": [
    {
      "fileMatch": ["^infrastructure/variables/versions-values\\.yaml$"],
      "matchStrings": ["repository:.*tag: \"(?<currentValue>.+?)\""],
      "datasourceTemplate": "docker"
    },
    {
      "fileMatch": ["^infrastructure/variables/versions-values\\.yaml$"],
      "matchStrings": ["name:.*version: \"(?<currentValue>.+?)\""],
      "datasourceTemplate": "helm"
    }
  ]
}
```

When updates are available, Renovate:
1. Creates a PR updating `versions-values.yaml`
2. GitHub Actions validates the changes
3. For Helm charts, also reminds to sync the `targetRevision` in the Application spec
4. Once merged, ArgoCD syncs the new versions

### 5. **GitHub Actions Protection**
The `helm-validate.yml` workflow verifies:
- ✅ All Helm templates render correctly
- ✅ All images come from `versions-values.yaml`
- ✅ Helm chart versions are in sync between files
- ✅ No hardcoded `latest` tags
- ✅ ArgoCD Applications are properly configured
- ✅ Renovate configuration is correct

## 🚀 Setup & Testing

### Local Testing
```bash
# Run validation test
./test-scripts/test-helm-local.sh

# This will verify:
# - Helm templates render correctly
# - All images are pinned (no 'latest')
# - Chart versions are in sync
```

### Setting Up Branch Protection
1. Go to GitHub: Settings → Branches → Add rule for `main`
2. Enable "Require status checks to pass before merging"
3. Select:
   - `validate-helm-templates`
   - `check-renovate-config`

### Enabling Renovate
1. Install [Renovate App](https://github.com/apps/renovate)
2. Renovate will automatically monitor and create PRs for version updates

## 🔄 Typical Version Update Workflow

### Container Image Update (Automated)
1. New image version available → Renovate creates PR
2. Updates `versions-values.yaml` with new tag
3. GitHub Actions validates
4. PR merged → ArgoCD syncs automatically

### Helm Chart Update (Semi-Automated)
1. New chart version available → Renovate creates PR
2. Updates `versions-values.yaml` with new version
3. GitHub Actions warns: "Update targetRevision in cert-manager.yaml"
4. Developer updates `management/cert-manager.yaml` targetRevision manually
5. PR merged → ArgoCD syncs with new chart version

## 📝 Files Reference

| File | Purpose | Who Updates |
|------|---------|------------|
| `infrastructure/variables/versions-values.yaml` | All versions (images + charts) | Renovate (automated) |
| `infrastructure/variables/APP-values.yaml` | App config | Manual |
| `infrastructure/APP/templates/*.yaml` | Deployment YAML | Manual |
| `management/cert-manager.yaml` | cert-manager Application | Manual (sync targetRevision) |
| `management/APP.yaml` | Other Applications | Manual |
| `renovate.json` | Renovate config | Manual (setup once) |

## ✅ Validation Checklist

GitHub Actions validates:
- [ ] All Helm templates render without errors
- [ ] YAML syntax is valid
- [ ] No hardcoded `latest` tags
- [ ] cert-manager targetRevision matches versions-values.yaml
- [ ] All ArgoCD Applications reference both value files
- [ ] Renovate is properly configured

## 🐛 Troubleshooting

### "Chart version mismatch" error
Update `management/cert-manager.yaml` targetRevision to match the version in `versions-values.yaml`:

```yaml
# In management/cert-manager.yaml
- repoURL: https://charts.jetstack.io
  chart: cert-manager
  targetRevision: v1.14.0  # Update this to match versions-values.yaml
```

### Renovate doesn't update chart versions
1. Verify `renovate.json` has the Helm datasource configured
2. Check Renovate logs in the PR
3. Helm chart updates may be on different release schedules

## 🎯 Summary

- **Single file**: `versions-values.yaml` manages all versions
- **Automated updates**: Renovate keeps versions current
- **Validated**: GitHub Actions ensures consistency
- **Zero duplication**: Each version defined once
- **Production-ready**: Full protection before merges
