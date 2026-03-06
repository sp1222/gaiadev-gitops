# GitHub Actions Workflow Documentation

## Helm Template Validation Workflow

This GitHub Actions workflow validates all Helm templates and image version configurations before allowing merges to `main`.

### What It Does

The workflow (`helm-validate.yml`) performs multiple validation checks:

1. **Helm Template Rendering** - Validates that all Helm templates render correctly with merged values
2. **Image Version Verification** - Ensures all image versions come from `versions-values.yaml` and no hardcoded `latest` tags exist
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

#### 3. versions-values.yaml Format Check  
Validates that the versions file is properly formatted and can be parsed by Helm.

#### 4. ArgoCD Application Configuration
Verifies that all ArgoCD Applications reference:
- `versions-values.yaml` for shared image versions
- App-specific values files

#### 5. Renovate Configuration  
Confirms that `renovate.json` is configured to monitor `infrastructure/variables/versions-values.yaml` for version updates.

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
cat renovate.json | grep "versions-values"
```

### Troubleshooting

If the workflow fails:

1. **Helm rendering errors** - Check that your templates use proper Helm syntax and `{{ .Values... }}` templates
2. **'latest' tag found** - Update the image to use pinned versions from `versions-values.yaml`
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
