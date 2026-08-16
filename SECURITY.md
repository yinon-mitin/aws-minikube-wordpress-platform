# Security Policy

## Reporting vulnerabilities

Do not publish credentials, private keys, generated passwords, Terraform state, inventory files, or live resource identifiers in a public issue. Use the repository's private vulnerability-reporting channel when available.

Include the affected component, reproduction steps, expected impact, and a safe proof of concept.

## Credential handling

- Workstation AWS credentials come from the standard AWS CLI/Terraform credential chain.
- EC2 uses an instance profile; no static AWS key is copied to the host.
- Database and Grafana passwords are generated on EC2 and stored with mode `0600`.
- `terraform.tfvars`, state, plans, generated inventory, and private keys are ignored by Git.
- Kubernetes and Helm Secrets are base64-encoded configuration, not encrypted storage. Protect cluster access.

If a secret is committed, revoke or rotate it immediately, inspect relevant AWS and cluster audit data, and remove it from Git history. Deleting it only from the latest commit is insufficient.

## Deployment boundary

This repository is a single-node reference platform. It has not undergone a production security review and should not host sensitive or public production workloads without redesigning identity, networking, TLS, secret management, persistence, backup, image pinning, and high availability.
