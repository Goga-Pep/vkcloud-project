#!/usr/bin/env bash
set -euo pipefail
ip="${1:?Supply public IP}"
curl -sSI "http://$ip/"
curl --fail --silent --show-error "https://$ip/db"
echo
for i in {1..10}; do
  curl --fail --silent --show-error -D - -o /dev/null "https://$ip/" | grep -i '^x-backend:'
done
