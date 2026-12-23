#!/bin/sh
set -eu

# Required environment variables:
#   SERVERFQDN  Hostname/CN for the OpenVPN server certificate and client remote.
#   CLIENTFQDN  Hostname/CN for the OpenVPN client certificate.
# Optional environment variable:
#   OQSSIGALG   Signature algorithm for CA/server/client keys (default: mayo2).
#               Check 'openssl list -signature-algorithms' for valid names.
: "${SERVERFQDN:?Set SERVERFQDN to the server hostname. Exiting.}"
: "${CLIENTFQDN:?Set CLIENTFQDN to the client hostname. Exiting.}"
OQSSIGALG=${OQSSIGALG:-mayo2}
umask 077

for hostname in "$SERVERFQDN" "$CLIENTFQDN"; do
    case "$hostname" in
        *[!A-Za-z0-9.-]* | -* | *.)
            echo "Invalid hostname: $hostname. Exiting." >&2
            exit 1
            ;;
    esac
done

for file in ca_key.key ca_cert.crt ca_cert.srl server_key.key server_cert.csr \
    server_cert.crt client_key.key client_cert.csr client_cert.crt server.config client.config; do
    if [ -e "$file" ]; then
        echo "Refusing to overwrite existing $file. Use a fresh volume or remove existing files. Exiting." >&2
        exit 1
    fi
done

started=0
cleanup_partial() {
    rc=$?
    trap - 0
    if [ "$rc" -ne 0 ] && [ "$started" -eq 1 ]; then
        rm -f ca_key.key ca_cert.crt ca_cert.srl server_key.key server_cert.csr \
            server_cert.crt client_key.key client_cert.csr client_cert.crt \
            server.config client.config
    fi
    exit "$rc"
}
trap cleanup_partial 0
started=1

echo "Creating $OQSSIGALG demo certificates for $SERVERFQDN and $CLIENTFQDN"
if ! openssl genpkey -algorithm "$OQSSIGALG" -out ca_key.key; then
    echo "Failed to generate key with OQSSIGALG='$OQSSIGALG'. Run 'openssl list -signature-algorithms' to see supported algorithms. Exiting." >&2
    exit 1
fi
openssl req -new -x509 -days 365 -key ca_key.key -subj '/CN=oqs-openvpn-demo CA' \
    -addext 'basicConstraints = critical,CA:TRUE' \
    -addext 'keyUsage = critical,keyCertSign,cRLSign' -out ca_cert.crt

openssl genpkey -algorithm "$OQSSIGALG" -out server_key.key
openssl req -new -key server_key.key -subj "/CN=$SERVERFQDN" -out server_cert.csr
openssl x509 -req -days 365 -in server_cert.csr -CA ca_cert.crt -CAkey ca_key.key \
    -CAcreateserial -extfile /home/openvpn/cert-extensions.cnf \
    -extensions server_cert -out server_cert.crt

openssl genpkey -algorithm "$OQSSIGALG" -out client_key.key
openssl req -new -key client_key.key -subj "/CN=$CLIENTFQDN" -out client_cert.csr
openssl x509 -req -days 365 -in client_cert.csr -CA ca_cert.crt -CAkey ca_key.key \
    -CAserial ca_cert.srl -extfile /home/openvpn/cert-extensions.cnf \
    -extensions client_cert -out client_cert.crt

cp /home/openvpn/server.config server.config
sed "s/oqsopenvpnserver/$SERVERFQDN/g" /home/openvpn/client.config > client.config
chmod 644 ca_cert.crt server_cert.crt client_cert.crt server.config client.config
