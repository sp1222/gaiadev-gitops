# Ephemeral Gotify test environment

This directory contains the first working example of an ephemeral deployment pattern for a low-risk app.

## Why this exists

The app under `apps/gotify` has been lightly parameterized so that it can be rendered into an isolated namespace and subdomain, without altering the live production Gotify configuration.

## How to use

1. Apply the ArgoCD app in `management/ephemeral-gotify.yaml`.
2. ArgoCD will create the `gotify-ephemeral` namespace and deploy the app there.
3. The app is reachable at `https://gotify-ephemeral.gaiadev`.
4. To test a candidate Renovate update, change the image tag in the values file or point the app to a PR branch revision.
5. Remove the app and namespace when finished.

## Notes

- This does not touch the wildcard cert configuration.
- The namespace and host are intentionally isolated from the live `gotify.gaiadev` service.
- The storage path is isolated under `/mnt/vol1/nfs/gotify-ephemeral`.
