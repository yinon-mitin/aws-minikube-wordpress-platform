#!/usr/bin/env bash
set -Eeuo pipefail

repository_files=()
while IFS= read -r -d '' path; do
  repository_files+=("$path")
done < <(git ls-files --cached --others --exclude-standard -z)

if (( ${#repository_files[@]} == 0 )); then
  echo "ERROR: no publishable repository files were found." >&2
  exit 1
fi

for path in "${repository_files[@]}"; do
  case "$path" in
    .env.example)
      ;;
    *.tfvars | *.tfvars.json | *.tfstate | *.tfstate.* | *.tfplan | ansible/inventory.ini | *.pem | *.key | *.p12 | *.pfx | *.jks | id_rsa | id_ed25519 | kubeconfig | *.kubeconfig | .env | .env.*)
      echo "ERROR: sensitive or generated file is eligible for commit: $path" >&2
      exit 1
      ;;
  esac
done

secret_patterns=(
  '(AKIA|ASIA)[A-Z0-9]{16}'
  '-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----'
  'aws_secret_access_key[[:space:]]*[:=]'
  'arn:aws:(iam|sts)::[0-9]{12}'
  'gh[pousr]_[A-Za-z0-9_]{20,}'
  'github_pat_[A-Za-z0-9_]{20,}'
  '/''Users/[^/[:space:]]+/'
)

for pattern in "${secret_patterns[@]}"; do
  if grep -IEn -- "$pattern" "${repository_files[@]}"; then
    echo "ERROR: potential secret or workstation-specific value matched: $pattern" >&2
    exit 1
  fi
done

echo "Repository safety checks passed."
