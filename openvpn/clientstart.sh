#!/bin/sh
set -eu

# KEMs/TLS groups default to the system-wide openssl.cnf (Groups = ...);
# override with a colon-separated list via TLS_GROUPS (--tls-groups).
cd /etc/openvpn

for file in ca_cert.crt client_cert.crt client_key.key client.config; do
    if [ ! -f "$file" ]; then
        echo "Missing /etc/openvpn/$file; run createcerts_and_config.sh first. Exiting." >&2
        exit 1
    fi
done

if [ -n "${TLS_GROUPS:-}" ]; then
    exec openvpn --config client.config --tls-groups "$TLS_GROUPS"
else
    exec openvpn --config client.config
fi
