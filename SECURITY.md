# Security notes: Restauranty

This is a bootcamp project. This file lists what is in the repository today and what is missing.

## In place

- AKS uses a system-assigned managed identity; its kubelet identity has the `AcrPull` role on the registry.
- Secrets are injected from a Kubernetes Secret. `.env` files are ignored by Git, and `k8s/secrets.yaml` holds placeholders only.
- Backend pods run as non-root, with a read-only root filesystem and all Linux capabilities dropped.
- Passwords are hashed with bcrypt. Login tokens (JWT) expire after 6 hours.
- The Ingress terminates TLS with a Let's Encrypt certificate (needs cert-manager) and limits request rate.
- NetworkPolicy manifests exist in `k8s/network-policy.yaml`.

## Not in place

- The `items`, `discounts` and user management (`/api/auth/users`) routes do not require a token.
- CORS allows any origin.
- NetworkPolicies are not enforced: the cluster has no network policy engine configured.
- The ACR admin account is enabled and used by the GitHub Actions pipeline.
- The frontend container runs as root.
- No image or dependency scanning, no Key Vault, no custom RBAC roles.
- Grafana starts with the default password `admin` and is exposed through a LoadBalancer. Change both before any real use.

## Reporting a problem

Please open a private security advisory on GitHub rather than a public issue.
