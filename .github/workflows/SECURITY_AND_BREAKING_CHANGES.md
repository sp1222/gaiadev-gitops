# Enhanced Security & Breaking Change Protection

## Overview

Two new protection mechanisms have been added to catch bugs and security issues before they reach production:

### 1. Image Vulnerability Scanning
**Workflow:** `.github/workflows/image-security-scan.yml`

Scans all Docker images in `versions-values.yaml` for known security vulnerabilities using Trivy.

**When it runs:**
- On every PR that modifies `versions-values.yaml`
- Daily at 2 AM UTC (scheduled scan of all images)
- Manually via workflow_dispatch

**What it does:**
- Extracts all Docker images from `versions-values.yaml`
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

**Auto-merge major versions (risky!):**
```json
{
  "packageRules": [
    {
      "matchUpdateTypes": ["major"],
      "automerge": true  // Force this through
    }
  ]
}
```

**Ignore major versions completely:**
```json
{
  "packageRules": [
    {
      "matchUpdateTypes": ["major"],
      "enabled": false  // Don't create PRs at all
    }
  ]
}
```

## Workflow: How It All Works Together

```
Developer Updates versions-values.yaml
             ↓
PR triggers GitHub Actions:
  1. helm-validate.yml (existing)
     ✓ YAML syntax
     ✓ Template rendering
     ✓ Configuration consistency
  
  2. image-security-scan.yml (NEW)
     ✓ Vulnerability scanning
     ✓ Security report
  
  3. (Implicit Renovate validation)
     ✓ Version format
     ✓ Registry reachability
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
   - Reviews migrationguide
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
  - CVE IDs (if available)

### Helm Validation Report
- **Location:** GitHub Actions → Artifacts → `helm-rendered-manifests`
- **Retention:** 7 days

## Limitations & What Still Needs Manual Review

### Caught by this system ✅
- Known security vulnerabilities (Trivy DB)
- Major version jumps (Renovate blocking)
- Configuration syntax errors
- Template rendering issues

### NOT caught (needs manual testing) ❌
- Logic errors in deployment logic
- Performance regressions
- Subtle API behavior changes
- Compatibility between microservices
- Resource consumption changes
- Database migration issues

**For these issues, you'll still need:**
- Staging environment testing
- Integration tests
- Monitoring in production
- Team expertise reviewing release notes

## Recommendations

### Daily Operations
1. **Let Renovate run:** Updates happen automatically for safe versions
2. **Review PRs:** Check major version updates for breaking changes
3. **Check artifacts:** Review security reports after merges
4. **Monitor deployments:** Watch for issues after sync

### Monthly Maintenance
- Review Trivy scan artifacts
- Check for accumulated CVEs
- Plan major version upgrades during maintenance windows
- Update security policy if needed

### When Breaking Changes Occur
1. **Read the release notes** - this is crucial!
2. **Check the migration guide** - breaking changes are documented
3. **Test in staging** - verify config changes work
4. **Roll back if needed** - revert to stable version
5. **Report issues** - upstream to image maintainers

## Files Changed

**New Workflows:**
- `.github/workflows/image-security-scan.yml`

**Updated Configuration:**
- `renovate.json` (major version blocking added)

**Documentation:**
- This file: `SECURITY_AND_BREAKING_CHANGES.md`

## Monitoring

### Check scan status in GitHub

1. Go to **Actions** tab
2. Look for "Image Security Scanning" workflow
3. View latest run:
   - ✅ All passed
   - ⚠️ Vulnerabilities found
   - ❌ Blocked images

### Set up notifications
Configure GitHub to notify you when:
- Vulnerability scans fail
- Major version PRs from Renovate
- Helm validation fails

## Troubleshooting

### "Vulnerability scan failed"
**Fix options:**
1. Update image to patched version
2. Switch to different image with better security
3. Document the risk acceptance (if acceptable)

### "Major version PR waiting for review"
**Check:**
1. Read the image release notes
2. Look for breaking changes
3. Check your configuration against new options
4. Test if possible before approving

### Security scan stuck/missing
**Common issues:**
1. Image registry is down (try again later)
2. Image doesn't exist (typo in versions-values.yaml)
3. Trivy database needs update (happens automatically)

---

**Summary:** This adds automatic vulnerability detection and major version gating while keeping minor/patch updates fast and automated. Still requires human review for breaking changes, but catches most security issues automatically.
