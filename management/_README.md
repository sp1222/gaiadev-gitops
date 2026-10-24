# Management

ArgoCD Application manifests for deploying infrastructure and applications to the cluster.

Each `.yaml` file in this directory defines an ArgoCD Application that references either infrastructure components or application workloads.

## Image & Chart Version Management

Complete setup for centralized, automated version management with GitHub Actions protection.

### 🎯 Overview

This project implements a **single source of truth** for all Docker image and Helm chart versions with:
- ✅ Centralized version management (`versions.yaml`) 
- ✅ Automated version updates via Renovate (both containers and charts)
- ✅ Helm-based template rendering with merged values
- ✅ GitHub Actions validation before merges
- ✅ Zero duplication across configuration files

### 📁 Architecture

```
management/
├── versions.yaml                 ← SINGLE SOURCE OF TRUTH
│                                   - All Docker image versions
│                                   - Maintained by Renovate

renovate.json                     ← Monitors versions.yaml

.github/workflows/
└── helm-validate.yml             ← CI/CD validation
```

### 📦 How It Works

#### 1. **Single Versions File**
`versions.yaml` contains all versions:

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

#### 2. **Container Images**
ArgoCD Applications reference the secrets file:

```yaml
spec:
  sources:
    - path: apps/gotify
      helm:
        valueFiles:
          - management/versions.yaml    # Shared versions
```

Deployment templates use Helm templating:

```yaml
containers:
  - name: gotify
    image: {{ .Values.images.gotifyServer.repository }}:{{ .Values.images.gotifyServer.tag }}
```

#### 3. **Helm Chart Versions**
Chart versions for specific management projects are checked directly via Renovate:

```yaml
spec:
  sources:
    - repoURL: https://charts.jetstack.io
      chart: cert-manager
      targetRevision: v1.14.0
```


#### 4. **Renovate Automation**
`renovate.json` monitors both container images and Helm charts:

```json
{
  "customManagers": [
    {
      "fileMatch": ["^management/versions\\.yaml$"],
      "matchStrings": ["repository:.*tag: \"(?<currentValue>.+?)\""],
      "datasourceTemplate": "docker"
    },
    {
      "fileMatch": ["^management/versions\\.yaml$"],
      "matchStrings": ["name:.*version: \"(?<currentValue>.+?)\""],
      "datasourceTemplate": "helm"
    },
    {
      "customType": "regex",
      "fileMatch": ["^management/.*\\.yaml$"],
      "matchStrings": [
        "targetRevision:\\s*[\"']?(?<currentValue>[^\"'\\s]+)"
      ],
      "depNameTemplate": "cert-manager",
      "packageNameTemplate": "https://charts.jetstack.io",
      "datasourceTemplate": "helm"
    },
  ]
}
```

When updates are available, Renovate:
1. Creates a PR updating `versions.yaml`
2. Adds a PR section listing each dependency's current and target version, plus a migration review checklist. Renovate's changelog/release notes remain in the PR when available; app-specific migration steps must be confirmed against those upstream notes.
3. GitHub Actions validates the changes
4. For Helm charts, also reminds to sync the `targetRevision` in the Application spec
5. Once merged, ArgoCD syncs the new versions

#### 5. **GitHub Actions Protection**
The `helm-validate.yml` workflow verifies:
- ✅ All Helm templates render correctly
- ✅ All images come from `versions.yaml`
- ✅ Helm chart versions are in sync between files
- ✅ No hardcoded `latest` tags
- ✅ ArgoCD Applications are properly configured
- ✅ Renovate configuration is correct

### 📝 Files Reference

| File | Purpose | Who Updates |
|------|---------|------------|
| `versions.yaml` | All versions (images + charts) | Renovate (automated) |
| `apps/APP/templates/*.yaml` | Deployment YAML | Manual |
| `management/cert-manager.yaml` | cert-manager Application | Manual (sync targetRevision) |
| `management/APP.yaml` | Other Applications | Manual |
| `renovate.json` | Renovate config | Manual (setup once) |
