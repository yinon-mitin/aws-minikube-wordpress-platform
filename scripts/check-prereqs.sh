#!/usr/bin/env bash
set -Eeuo pipefail

required_commands=(aws terraform ansible-playbook ssh curl jq)
missing=()

for command_name in "${required_commands[@]}"; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    missing+=("$command_name")
  fi
done

if (( ${#missing[@]} > 0 )); then
  printf 'ERROR: missing required commands: %s\n' "${missing[*]}" >&2
  exit 1
fi

if [[ -z "${SSH_PRIVATE_KEY_PATH:-}" ]]; then
  echo "ERROR: export SSH_PRIVATE_KEY_PATH=/absolute/path/to/key.pem" >&2
  exit 1
fi

if [[ ! -f "$SSH_PRIVATE_KEY_PATH" ]]; then
  echo "ERROR: SSH_PRIVATE_KEY_PATH does not point to a file: $SSH_PRIVATE_KEY_PATH" >&2
  exit 1
fi

echo "Checking AWS identity..."
aws sts get-caller-identity --output table

echo "All local prerequisites are available."
