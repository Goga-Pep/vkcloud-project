# Развёртывание веб-приложения в VK Cloud

Учебный проект Георгия Дубровина. Цель проекта — развернуть веб-приложение в VK Cloud с помощью Terraform и Ansible. Terraform создаёт сеть, три виртуальные машины Ubuntu 22.04 и базу данных MySQL 8.0 в облаке. Ansible устанавливает приложение Flask с Gunicorn и настраивает балансировщик HAProxy. Приложение показывает, какой сервер обработал запрос, и проверяет подключение к базе данных.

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
| HAProxy | `10.44.20.10` | Приём запросов, перенаправление с HTTP на HTTPS и распределение нагрузки |
| Flask app1 | `10.44.20.11` | Обработка запросов и доступ к MySQL |
| Flask app2 | `10.44.20.12` | Обработка запросов и доступ к MySQL |
| MySQL 8.0 | Адрес из `mysql_ip` | База и пользователь `flaskapp` |
| Управляющая Ubuntu | Переменная `controller_cidr` | Запуск Terraform и Ansible |

У HAProxy есть публичный (плавающий) IP-адрес. Серверы Flask и MySQL доступны только внутри частной сети. В проекте используется один HAProxy. Для проверки отказоустойчивости отключается один из двух серверов приложения.

## Что в репозитории

| Путь | Содержимое |
| --- | --- |
| `*.tf` | Сеть, маршрутизатор, правила доступа, ВМ, MySQL и данные о созданных ресурсах |
| `app/` | Исходный код Flask, Gunicorn, проверка подключения к MySQL и лицензия исходного приложения |
| `ansible/` | Роли Ansible, playbook, пример списка серверов (inventory) и переменных Vault |
| `scripts/` | Подготовка контроллера и проверка приложения |

## Как развернуть проект

### 1. Подготовка управляющей ВМ

Создайте управляющую ВМ с доступом по SSH с вашего IPv4 `/32`. У управляющей ВМ должен быть доступ к HAProxy по частной сети. Если инфраструктура создаётся с нуля, контроллер можно разместить в отдельной сети и настроить маршрут до HAProxy после создания его сети. Установите [Terraform](https://developer.hashicorp.com/terraform/install) версии 1.12.2, скачайте репозиторий с помощью Git и запустите следующие команды из папки проекта.

```bash
bash scripts/bootstrap-controller.sh
export PATH="$HOME/.venvs/dubrovin-ansible/bin:$PATH"
```

### 2. Настройка Terraform и паролей

Скопируйте пример и укажите проект, образ Ubuntu 22.04, доступные названия конфигураций ВМ (flavor), текущий публичный IPv4 администратора `/32`, частный IPv4 контроллера `/32` и содержимое `~/.ssh/dubrovin-production.pub`. Для API используйте сервисную учётную запись этого проекта.

```bash
cp terraform.tfvars.example terraform.tfvars
read -rp 'Логин сервисной учётной записи VK Cloud: ' OS_USERNAME
read -rsp 'Пароль сервисной учётной записи VK Cloud: ' OS_PASSWORD
printf '\n'
export OS_USERNAME OS_PASSWORD
ansible-vault create ansible/group_vars/all/vault.yml
```

Заполните Vault по примеру `ansible/group_vars/all/vault.yml.example`. Укажите сложный пароль MySQL и IP-адрес администратора с маской `/32`. После создания ресурсов добавьте частный адрес MySQL с помощью `ansible-vault edit`.

```bash
TF_VAR_db_password="$(ansible-vault view ansible/group_vars/all/vault.yml | python -c 'import sys, yaml; print(yaml.safe_load(sys.stdin)["vault_db_password"])')"
export TF_VAR_db_password
terraform init
terraform fmt -check
terraform validate
terraform plan -out=deploy.tfplan
terraform show deploy.tfplan
```

Проверьте, какие ресурсы Terraform собирается создать. Если всё верно, выполните следующие команды на управляющей ВМ.

```bash
terraform apply deploy.tfplan
terraform output
unset OS_USERNAME OS_PASSWORD TF_VAR_db_password
```

### 3. Настройка серверов через Ansible

Проверьте отпечатки SSH-ключей серверов через консоль ВМ в VK Cloud. В файле inventory укажите плавающий IP в `public_ip`, а на той же строке заполните `controller_cidr`, чтобы настроить доступ к HAProxy по SSH. Укажите адрес MySQL из `terraform output -json mysql_ip` в зашифрованном `vault_db_host`.

Добавьте на управляющей ВМ настройки SSH для подключения через HAProxy. В примере указан его частный IP-адрес.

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

Сервис `flaskapp` запускается под отдельным пользователем. К MySQL по порту TCP 3306 могут подключаться только два сервера приложения. Публичный SSH разрешён по IPv4 администратора, а SSH к app-серверам идёт через HAProxy. HAProxy принимает подключения на портах 80 и 443. Для HTTPS используется сертификат Let's Encrypt с коротким сроком действия. Таймер systemd запускает проверку его продления. Порт 80 нужен для проверки при выпуске сертификата (HTTP-01).

## Проверка работы приложения

Выполните команды из папки проекта на компьютере, с которого доступен плавающий IP-адрес.

```bash
bash scripts/test.sh PUBLIC_IP
curl -fsS https://PUBLIC_IP/health
```

| Запрос | Ожидаемый результат |
| --- | --- |
| `GET http://PUBLIC_IP/` | HTTP 301 и заголовок `Location` с адресом HTTPS |
| `GET https://PUBLIC_IP/health` | HTTP 200 и успешная проверка MySQL |
| `GET https://PUBLIC_IP/db` | Имя `flaskapp`, версия MySQL и имя сервера |
| Повторные запросы `GET https://PUBLIC_IP/` | В `X-Backend` появляются имена обоих серверов приложения |

Чтобы проверить работу при отказе одного сервера, остановите службу `flaskapp` на app1. Дождитесь, пока HAProxy обнаружит, что сервер недоступен, и повторите запросы: их должен обрабатывать app2. Затем снова запустите службу на app1 и проверьте, что запросы распределяются между обоими серверами. Для ручной проверки сертификата используйте `openssl s_client -connect PUBLIC_IP:443 -verify_ip PUBLIC_IP -verify_return_error`.

## Хранение данных и удаление ресурсов

Храните `terraform.tfstate`, сохранённые планы, `terraform.tfvars`, заполненный inventory, Vault и SSH-ключи в защищённом месте. Terraform state может содержать пароль базы. После защиты проекта сохраните нужные данные и сделайте резервную копию. Составьте план удаления командой `terraform plan -destroy -out=destroy.tfplan`. Применяйте план только после проверки списка ресурсов. Управляющую ВМ удаляйте отдельно, после сохранения нужных файлов.

## Источники

- [Документация провайдера VKCS](https://registry.terraform.io/providers/vk-cs/vkcs/latest/docs)
- [Документация Ansible](https://docs.ansible.com/projects/ansible/latest/)
- [Исходное Flask-приложение и лицензия](https://github.com/mmumshad/simple-webapp-flask/tree/9cbf47d743437b09750fcb16548a382d2a3e37c1)
- [IP-сертификаты Let's Encrypt и Certbot](https://letsencrypt.org/2026/03/11/shorter-certs-certbot/)
