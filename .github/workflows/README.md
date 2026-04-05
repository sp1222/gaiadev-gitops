# GitHub Actions Workflow Documentation

## Helm Template Validation Workflow

This GitHub Actions workflow validates all Helm templates and image version configurations before allowing merges to `main`.

### What It Does

The workflow (`helm-validate.yml`) performs multiple validation checks:

1. **Helm Template Rendering** - Validates that all Helm templates render correctly with merged values
2. **Image Version Verification** - Ensures all image versions come from `versions.yaml` and no hardcoded `latest` tags exist
3. **Configuration Validation** - Verifies that ArgoCD Applications are properly configured to use `valueFiles`
4. **Renovate Configuration** - Confirms Renovate is configured to monitor and update image versions

### When It Runs

The workflow automatically runs when:
- A pull request is opened/updated targeting the `main` branch
- Changes are made to files in `infrastructure/`
- Changes are made to `renovate.json`
- Changes are made to `.github/workflows/helm-validate.yml`

### Workflow Steps

#### 1. Helm Template Validation
```bash
./test-helm-local.sh
```
Tests each service's Helm templates with merged values files to ensure:
- Templates render without errors
- YAML is syntactically valid
- All image references are properly resolved

#### 2. No Hardcoded Latest Tags
Searches all YAML files for hardcoded `image:...:latest` tags and fails if found. This ensures all versions are centrally managed.

#### 3. versions.yaml Format Check  
Validates that the versions file is properly formatted and can be parsed by Helm.

#### 4. ArgoCD Application Configuration
Verifies that all ArgoCD Applications reference:
- `versions.yaml` for shared image versions
- App-specific values files

#### 5. Renovate Configuration  
Confirms that `renovate.json` is configured to monitor `management/versions.yaml` for version updates.

### Artifacts

The workflow generates and uploads:
- **helm-rendered-manifests** - The actual rendered YAML files for all services
- Retention: 7 days (for reference if needed)

These can be downloaded from the "Artifacts" section of the workflow run in GitHub.

### PR Comments

Upon successful validation, the workflow automatically comments on the PR with:
- ✅ Validation status
- Link to rendered manifests in artifacts

### Branch Protection Rules

To enforce this validation:

1. Go to your repository Settings → Branches
2. Add a branch protection rule for `main`
3. Under "Require status checks to pass before merging", check:
   - ✓ `validate-helm-templates`
   - ✓ `check-renovate-config`

This prevents any PRs from being merged unless all checks pass.

### Local Testing

You can run the same validation locally before pushing:

```bash
# Test Helm rendering
./test-helm-local.sh

# Verify no 'latest' tags
grep -r "image:.*:latest" infrastructure/ --include="*.yaml" --include="*.yml"

# Validate renovate.json
cat renovate.json | grep "versions"
```

### Troubleshooting

If the workflow fails:

1. **Helm rendering errors** - Check that your templates use proper Helm syntax and `{{ .Values... }}` templates
2. **'latest' tag found** - Update the image to use pinned versions from `versions.yaml`
3. **valueFiles not found** - Verify the relative paths in ArgoCD Applications are correct
4. **Renovate config error** - Check that the file path in `fileMatch` matches where your versions file is located

### Extending the Workflow

You can add additional checks such as:
- ArgoCD sync dry-runs
- Security scanning
- Cost analysis
- Additional YAML linting

Example additions to the workflow:

```yaml
      - name: Additional validation
        run: |
          # Add your custom validation here
          echo "Running custom checks..."
```

### Workflow Performance

The workflow typically completes in:
- **1-2 minutes** on standard GitHub runners
- No special runners or permissions required

---

## Security & Breaking Change Protection

Two protection mechanisms ensure security and stability before changes reach production:

### 1. Image Vulnerability Scanning
**Workflow:** `.github/workflows/image-security-scan.yml`

Scans all Docker images in `versions.yaml` for known security vulnerabilities using Trivy.

**When it runs:**
- On every PR that modifies `versions.yaml`
- Daily at 2 AM UTC (scheduled scan of all images)
- Manually via workflow_dispatch

**What it does:**
- Extracts all Docker images from `versions.yaml`
- Scans each image with Trivy vulnerability scanner
- Fails if HIGH or CRITICAL vulnerabilities are found
- Generates a detailed vulnerability report
- Comments on PR with security findings

**Example output:**
```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Scanning: gotify/server:2.9.1
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✓ No HIGH or CRITICAL vulnerabilities found

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Scanning: vaultwarden/server:1.35.4
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✓ No HIGH or CRITICAL vulnerabilities found

✅ All images passed security scan!
```

**What it catches:**
- ✅ Known CVEs in Docker images
- ✅ Outdated base images with known vulnerabilities
- ✅ Unpatched software versions
- ❌ Logic errors in code (still requires testing)
- ❌ Configuration mistakes (caught by helm-validate.yml)

### 2. Major Version Auto-Merge Blocking
**Configuration:** `renovate.json`

Prevents automatic merging of major version updates while still auto-merging minor/patch updates.

**Behavior:**
```
Minor/Patch updates:   auto-merge ✅
Major updates:         require manual review ⚠️
```

**When Renovate finds a major version:**
1. Creates a PR (not auto-approved)
2. GitHub Actions still validates it
3. Requires human review before merge
4. Forces you to check release notes for breaking changes

**Example:**
```
gotify/server updated from 2.9.1 → 3.0.0
  → Creates PR ← requires manual review
  → You read the release notes
  → You verify it won't break your config
  → You approve and merge
```

**What it catches:**
- ✅ Breaking API changes
- ✅ Removed configuration options
- ✅ Changed behavior that might affect your setup
- ❌ Subtle behavioral changes (still requires testing)

## Configuration

### Vulnerability Scanning Customization

In `.github/workflows/image-security-scan.yml`:

**Change severity threshold:**
```yaml
# In workflow_dispatch inputs
options:
  - CRITICAL    # Only fail on critical
  - HIGH        # Critical + High (default)
  - MEDIUM      # Critical + High + Medium
  - LOW         # Everything
```

**Disable daily scheduled scan:**
Comment out in the workflow:
```yaml
  schedule:
    # - cron: '0 2 * * *'  # Disabled
```

### Major Version Handling Customization

In `renovate.json`:

**Do not auto-merge major versions**
```json
{
  "packageRules": [
    {
      "matchUpdateTypes": ["major"],
      "automerge": false  // Prevents auto-deployment
    }
  ]
}
```

## Complete Workflow: How It All Works Together

```
Developer Updates versions.yaml
             ↓
PR triggers GitHub Actions:
  1. helm-validate.yml (existing)
     ✓ YAML syntax
     ✓ Template rendering
     ✓ Configuration consistency
     ✓ Renovate configuration
  
  2. image-security-scan.yml (NEW)
     ✓ Vulnerability scanning
     ✓ Security report
             ↓
ALL CHECKS PASS?
  YES → Can merge
  NO  → Must fix issues
             ↓
Merge to main
             ↓
Renovate Automation (if it was Renovate):
  1. Check update type:
     - Major? → Requires manual approval
     - Minor/Patch? → Auto-merges
  2. Comment on PR with merge status
             ↓
ArgoCD detects change
             ↓
Auto-syncs to cluster with new version
```

## Practical Examples

### Scenario 1: Minor Version Update
```
Renovate PR: gotify/server 2.9.1 → 2.9.2

1. GitHub Actions validates: ✅
2. Security scan runs: ✅ No vulnerabilities
3. Renovate auto-merges: ✅ (it's a patch)
4. ArgoCD syncs: ✅ New version deployed
```

### Scenario 2: Major Version Update
```
Renovate PR: gotify/server 2.9.1 → 3.0.0

1. GitHub Actions validates: ✅
2. Security scan runs: ✅ No vulnerabilities
3. Renovate creates PR: ⏳ Waiting for review
4. Developer sees PR:
   - Reads release notes
   - Checks for breaking changes
   - Reviews migration guide
   - Approves manually
5. ArgoCD syncs: ✅ New version deployed
```

### Scenario 3: Vulnerable Image
```
Renovate PR: image with CVE fix available

1. GitHub Actions validates: ✅
2. Security scan runs: ❌ HIGH severity CVE found
3. PR blocked until:
   - Image is patched, OR
   - Risk is documented and accepted
4. Fix the issue: 
   - Update to patched version, OR
   - Switch to alternative image
```

## Artifacts & Reports

### Security Report
- **Location:** GitHub Actions → Artifacts → `vulnerability-report`
- **Format:** Markdown with vulnerability details
- **Retention:** 30 days
- **Contents:**
  - List of all scanned images
  - Vulnerability count per image
  - Severity levels
