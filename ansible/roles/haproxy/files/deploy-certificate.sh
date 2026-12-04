#!/bin/sh
set -eu
umask 077
dir=/etc/letsencrypt/live/dubrovin-ip
target=/etc/haproxy/certs/dubrovin-ip.pem
tmp=$(mktemp /etc/haproxy/certs/.bundle.XXXXXX)
trap 'rm -f "$tmp"' EXIT
cat "$dir/fullchain.pem" "$dir/privkey.pem" > "$tmp"
if ! cmp -s "$tmp" "$target"; then
    mv "$tmp" "$target"
    echo updated
fi
if [ "${1:-}" != --assemble-only ]; then
    haproxy -c -f /etc/haproxy/haproxy.cfg
    systemctl reload-or-restart haproxy
fi
