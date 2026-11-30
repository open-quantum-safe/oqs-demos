#!/bin/sh
set -eu
cd /etc/openvpn

for file in ca_cert.crt client_cert.crt client_key.key client.config; do
    if [ ! -f "$file" ]; then
        echo "Missing /etc/openvpn/$file; run createcerts_and_config.sh first" >&2
        exit 1
    fi
done

exec openvpn --config client.config --tls-groups "${TLS_GROUPS:-x25519_frodo640aes}"
