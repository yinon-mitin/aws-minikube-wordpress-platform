# AWS Minikube WordPress Platform

[English README](README.md)

Автоматизированный platform-engineering проект: Terraform создаёт изолированную инфраструктуру AWS, Ansible подготавливает EC2 как Minikube host, а Helm разворачивает WordPress, MariaDB, NGINX Ingress, Prometheus и Grafana.

Основная и наиболее полная документация находится в английском [README.md](README.md).

## Результат

Проект создаёт:

- отдельную VPC, public subnet, Internet Gateway и routing;
- Ubuntu EC2 `t3.large` с зашифрованным gp3-диском и IMDSv2;
- Security Group, открывающую 22, 8080 и 3000 только для вашего CIDR;
- IAM role/profile для работы EC2 с двумя ECR repositories;
- ECR repositories для WordPress и MariaDB;
- Minikube с Docker driver;
- WordPress Deployment с двумя replicas, Service и Ingress;
- MariaDB StatefulSet, headless Service и PVC;
- kube-prometheus-stack и автоматически загруженный Grafana dashboard;
- systemd timer для обновления ECR pull secret.

## Быстрый запуск

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Заполните `owner`, `allowed_cidr`, `key_name` и при необходимости регион. AWS profile задаётся стандартной переменной окружения:

```bash
export AWS_PROFILE=default
```

Укажите путь к приватному ключу:

```bash
export SSH_PRIVATE_KEY_PATH=/absolute/path/to/private-key.pem
chmod 600 "$SSH_PRIVATE_KEY_PATH"
```

Проверьте проект и запустите deployment:

```bash
make validate
./scripts/deploy.sh
```

После завершения получите IP:

```bash
terraform -chdir=terraform output -raw ec2_public_ip
```

Добавьте локальную запись:

```text
EC2_PUBLIC_IP wordpress.local
```

Доступ:

- WordPress: `http://wordpress.local:8080`
- Grafana: `http://EC2_PUBLIC_IP:3000`

Проверка:

```bash
./scripts/verify.sh
```

## Очистка

Проект создаёт платные AWS-ресурсы. После работы обязательно выполните:

```bash
./scripts/destroy.sh
```

Скрипт покажет destroy plan, запросит подтверждение и удалит EC2, ECR, IAM и сетевую инфраструктуру Terraform.

## Безопасность

- Не публикуйте `terraform.tfvars`, state, планы, приватные ключи и Ansible inventory.
- Никогда не используйте `allowed_cidr = "0.0.0.0/0"`.
- Пароли MariaDB и Grafana генерируются на EC2 и не попадают в Git или Terraform state.
- Основной `README.md` всегда остаётся англоязычным; этот файл является дополнительным переводом.

Подробности об архитектуре, эксплуатации, CI, ограничениях и troubleshooting находятся в [README.md](README.md) и папке `docs/`.
