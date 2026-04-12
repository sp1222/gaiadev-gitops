# Bootstrap

Bootstrap is used for bootstrapping argocd for git-ops.  You will find a `root.yaml` file that defines the bootstrap for argocd in the gaiadev server.

## ArgoCD Gotchas to be aware of

* ArgoCD redis secret — ArgoCD v2.13+ and v3.x require argocd-redis secret to exist before install. Pre-create it: kubectl create secret generic argocd-redis --namespace argocd --from-literal=auth="$(openssl rand -base64 32)"
* ArgoCD redirect loop — disable ArgoCD's internal TLS with kubectl patch configmap argocd-cmd-params-cm -n argocd --type=merge -p '{"data":{"server.insecure":"true"}}' when using an external ingress controller.

Firewall rules also have to be setup, see the server's [README](../server/README.md) for details.

## ArgoCD Sync with GitHub

A private-public key needs to be generated for ArgoCD to sync repository changes committed to the main branch for deployment purposes.

```sh
# Generate a new SSH key pair for ArgoCD
ssh-keygen -t ed25519 -C "argocd@gaiadev" -f ~/.ssh/deploy_key -N ""

# Display the public key - this goes into GitHub
cat ~/.ssh/deploy_key.pub
```

After adding the public key is added to Github, the private key needs to become a kubernetes secret.

```sh
# Add the private key as a secret for ArgoCD - we'll add this to ArgoCD
kubectl create secret generic argocd-repo-gaiadev-gitops \
  -n argocd \
  --from-literal=type=git \
  --from-literal=url=git@github.com:sp1222/gaiadev-gitops.git \
  --from-literal=sshPrivateKey="$(cat ~/.ssh/argocd_deploy_key)" \
  --dry-run=client -o yaml | \
  kubectl label --local -f - \
  argocd.argoproj.io/secret-type=repository \
  -o yaml | \
  kubectl apply -f -
```
