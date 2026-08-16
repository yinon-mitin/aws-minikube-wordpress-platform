SHELL := /usr/bin/env bash

.PHONY: help fmt init validate repository-safety terraform-validate ansible-validate helm-validate shell-validate deploy verify destroy

help:
	@printf '%s\n' \
	  'make validate  - run all static checks without creating AWS resources' \
	  'make deploy    - provision AWS and deploy the Kubernetes stack' \
	  'make verify    - run local and remote smoke checks' \
	  'make destroy   - destroy all Terraform-managed AWS resources'

fmt:
	terraform -chdir=terraform fmt -recursive

init:
	terraform -chdir=terraform init -backend=false

terraform-validate: init
	terraform -chdir=terraform fmt -check -recursive
	terraform -chdir=terraform validate

ansible-validate:
	ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook \
	  --syntax-check \
	  --inventory ansible/inventory.ini.example \
	  ansible/playbook.yml

helm-validate:
	helm lint helm/wordpress-stack \
	  --set wordpress.image.repository=example.invalid/wordpress \
	  --set database.image.repository=example.invalid/mariadb \
	  --set-string credentials.password=0123456789abcdef \
	  --set-string credentials.rootPassword=fedcba9876543210
	helm template wordpress helm/wordpress-stack \
	  --namespace wordpress \
	  --set wordpress.image.repository=example.invalid/wordpress \
	  --set database.image.repository=example.invalid/mariadb \
	  --set-string credentials.password=0123456789abcdef \
	  --set-string credentials.rootPassword=fedcba9876543210 >/dev/null
	helm lint helm/observability
	helm template platform-observability helm/observability --namespace monitoring >/dev/null
	jq empty helm/observability/dashboards/wordpress-platform.json

shell-validate:
	find scripts -type f -name '*.sh' -exec bash -n {} +

repository-safety:
	./scripts/check-repository-safety.sh

validate: repository-safety terraform-validate ansible-validate helm-validate shell-validate

deploy:
	./scripts/deploy.sh

verify:
	./scripts/verify.sh

destroy:
	./scripts/destroy.sh
