# Contributing

Contributions are welcome when they preserve the project's automation, cleanup, and security boundaries.

## Local validation

Install Terraform, Helm, Ansible Core, `jq`, and a shell syntax checker, then run:

```bash
make validate
```

Changes to Helm templates should include a successful `helm lint` and `helm template`. Changes to Terraform must remain formatted and must pass `terraform validate`. Automation changes must keep secrets out of command output and the repository.

## Pull requests

Describe:

- the problem being solved;
- the behavior before and after the change;
- local validation performed;
- AWS cost or replacement implications;
- cleanup behavior;
- security or compatibility tradeoffs.

Do not run live AWS deployment tests from pull requests or require repository AWS credentials for CI.
