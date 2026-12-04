#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
sudo apt-get update
sudo apt-get install -y python3-venv openssh-client
python3 -m venv "$HOME/.venvs/dubrovin-bootstrap"
"$HOME/.venvs/dubrovin-bootstrap/bin/pip" install 'uv==0.13.12'
uv="$HOME/.venvs/dubrovin-bootstrap/bin/uv"
"$uv" venv --python 3.13 "$HOME/.venvs/dubrovin-ansible"
"$uv" pip install --python "$HOME/.venvs/dubrovin-ansible/bin/python" 'ansible-core==2.22.1'
"$HOME/.venvs/dubrovin-ansible/bin/ansible-galaxy" collection install --no-cache -r ansible/requirements.yml
install -d -m 700 "$HOME/.ssh"
if [[ ! -e "$HOME/.ssh/dubrovin-production" ]]; then
    ssh-keygen -q -t rsa -b 3072 -N '' -f "$HOME/.ssh/dubrovin-production" -C 'dubrovin-production'
fi
test -s "$HOME/.ssh/dubrovin-production.pub"
printf 'Публичный SSH-ключ находится в %s\n' "$HOME/.ssh/dubrovin-production.pub"
