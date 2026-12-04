# Конвергентная инфраструктура в VK Cloud

Проект Георгия Дубровина. Terraform создаёт сеть, три виртуальные машины Ubuntu 22.04 и управляемую MySQL 8.0. Ansible разворачивает Flask-приложение с Gunicorn и настраивает HAProxy. Приложение показывает обслуживший запрос узел и проверяет соединение с базой.

```mermaid
flowchart TB
    client["Клиент"] -->|"HTTPS"| proxy["HAProxy · MS1"]
    proxy -->|"HTTP и проверка /health"| app1["Flask app1 · GZ1"]
    proxy -->|"HTTP и проверка /health"| app2["Flask app2 · ME1"]
    app1 -->|"TCP 3306"| db["Managed MySQL 8.0 · MS1"]
    app2 -->|"TCP 3306"| db
    controller["Ubuntu · Terraform и Ansible"] -->|"SSH по частной сети"| proxy
```

| Компонент | Частный адрес | Назначение |
| --- | --- | --- |
| HAProxy | `10.44.20.10` | Внешний вход, редирект HTTP → HTTPS и балансировка |
| Flask app1 | `10.44.20.11` | Обработка запросов и доступ к MySQL |
| Flask app2 | `10.44.20.12` | Обработка запросов и доступ к MySQL |
| MySQL 8.0 | Выход Terraform `mysql_ip` | База и пользователь `flaskapp` |
| Управляющая Ubuntu | Входная переменная `controller_cidr` | Запуск Terraform и Ansible |

HAProxy получает плавающий IP. У Flask и MySQL адреса только в частной сети. В учебном стенде один HAProxy. Проверка отказа охватывает отказ одного сервера приложения.

## Что в репозитории

| Путь | Содержимое |
| --- | --- |
| `*.tf` | Сеть, маршрутизатор, правила доступа, ВМ, MySQL и выходные значения |
| `app/` | Исходный код Flask, Gunicorn, MySQL-проверка и лицензия исходного приложения |
| `ansible/` | Роли, playbook и примеры inventory и переменных Vault |
| `scripts/` | Подготовка контроллера и проверка приложения |

## Развёртывание

### 1. Подготовить управляющую Ubuntu

Создайте управляющую ВМ с доступом по SSH с вашего IPv4 `/32`. Для этого варианта она должна иметь частный адрес в сети с доступом к будущему HAProxy. При развёртывании с нуля можно создать контроллер в отдельной управляющей сети и настроить частный маршрут до HAProxy после создания его сети. Установите [Terraform](https://developer.hashicorp.com/terraform/install) версии 1.12.2, клонируйте репозиторий и из его корня выполните подготовку Ansible.

```bash
bash scripts/bootstrap-controller.sh
export PATH="$HOME/.venvs/dubrovin-ansible/bin:$PATH"
```

### 2. Задать параметры и секреты

Скопируйте пример и укажите проект, образ Ubuntu 22.04, подтверждённые имена flavor, текущий публичный IPv4 администратора `/32`, частный IPv4 контроллера `/32` и содержимое `~/.ssh/dubrovin-production.pub`. Для API используйте сервисную учётную запись этого проекта.

```bash
cp terraform.tfvars.example terraform.tfvars
read -rp 'Логин сервисной учётной записи VK Cloud: ' OS_USERNAME
read -rsp 'Пароль сервисной учётной записи VK Cloud: ' OS_PASSWORD
printf '\n'
export OS_USERNAME OS_PASSWORD
ansible-vault create ansible/group_vars/all/vault.yml
```

Заполните Vault по примеру `ansible/group_vars/all/vault.yml.example`. Задайте сложный пароль MySQL и тот же `/32` администратора. Частный адрес MySQL добавьте после применения плана через `ansible-vault edit`.

```bash
TF_VAR_db_password="$(ansible-vault view ansible/group_vars/all/vault.yml | python -c 'import sys, yaml; print(yaml.safe_load(sys.stdin)["vault_db_password"])')"
export TF_VAR_db_password
terraform init
terraform fmt -check
terraform validate
terraform plan -out=deploy.tfplan
terraform show deploy.tfplan
```

После просмотра плана примените его на контроллере.

```bash
terraform apply deploy.tfplan
terraform output
unset OS_USERNAME OS_PASSWORD TF_VAR_db_password
```

### 3. Настроить серверы

Сверьте отпечатки SSH с консолью соответствующих ВМ VK Cloud. Сохраните адрес плавающего IP в `public_ip` в inventory, а значение `controller_cidr` на той же строке — для правила SSH на HAProxy. Укажите адрес MySQL из `terraform output -json mysql_ip` в зашифрованном `vault_db_host`.

Добавьте на контроллере профиль SSH для промежуточного узла. Пример использует адрес HAProxy в частной сети.

```sshconfig
Host dubrovin-haproxy
    HostName 10.44.20.10
    User ubuntu
    IdentityFile ~/.ssh/dubrovin-production
    IdentitiesOnly yes
```

```bash
cp ansible/inventory.ini.example ansible/inventory.ini
ansible-vault edit ansible/group_vars/all/vault.yml
cd ansible
ansible all -m ping --ask-vault-pass
ansible-playbook site.yml --ask-vault-pass
```

Сервис `flaskapp` запускается под отдельным пользователем. Доступ к MySQL по TCP 3306 получают два app-сервера. Публичный SSH разрешён по IPv4 администратора, а SSH к app-серверам идёт через HAProxy. HAProxy слушает 80 и 443. Для публичного IPv4 выпускается короткоживущий сертификат Let's Encrypt, а его продление проверяет таймер systemd. Входящий порт 80 нужен для HTTP-01.

## Проверка после развёртывания

Запустите из корня проекта с клиента, у которого есть доступ к плавающему IP.

```bash
bash scripts/test.sh PUBLIC_IP
curl -fsS https://PUBLIC_IP/health
```

| Запрос | Ожидаемый результат |
| --- | --- |
| `GET http://PUBLIC_IP/` | HTTP 301 и заголовок `Location` с адресом HTTPS |
| `GET https://PUBLIC_IP/health` | HTTP 200 и успешная проверка MySQL |
| `GET https://PUBLIC_IP/db` | Имя `flaskapp`, версия MySQL и имя узла |
| Повторные запросы `GET https://PUBLIC_IP/` | В `X-Backend` появляются оба app-сервера |

Чтобы проверить восстановление, остановите `flaskapp` на app1, дождитесь переключения проверок здоровья, повторите запросы и запустите службу обратно. После восстановления проверьте ответы от обоих узлов. Для ручной проверки сертификата используйте `openssl s_client -connect PUBLIC_IP:443 -verify_ip PUBLIC_IP -verify_return_error`.

## Состояние и удаление

Храните `terraform.tfstate`, сохранённые планы, `terraform.tfvars`, реальный inventory, Vault и SSH-ключи в защищённом месте. Terraform state может содержать пароль базы. При удалении после защиты сделайте резервную копию данных, проверьте `terraform plan -destroy -out=destroy.tfplan` и применяйте его только после проверки. Управляющая ВМ создана отдельно и удаляется отдельно, после сохранения нужных данных.

## Источники

- [Документация провайдера VKCS](https://registry.terraform.io/providers/vk-cs/vkcs/latest/docs)
- [Документация Ansible](https://docs.ansible.com/projects/ansible/latest/)
- [Исходное Flask-приложение и лицензия](https://github.com/mmumshad/simple-webapp-flask/tree/9cbf47d743437b09750fcb16548a382d2a3e37c1)
- [IP-сертификаты Let's Encrypt и Certbot](https://letsencrypt.org/2026/03/11/shorter-certs-certbot/)
