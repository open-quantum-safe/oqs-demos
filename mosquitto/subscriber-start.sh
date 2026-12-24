#!/bin/bash
# This shell script is made by Chia-Chin Chung <60947091s@gapps.ntnu.edu.tw>
set -euo pipefail
umask 077

case "$SUB_IP" in
    '' | *[!A-Za-z0-9.-]* | -* | *.)
        echo "Invalid SUB_IP: $SUB_IP. Use a certificate name." >&2
        exit 1
        ;;
esac

mkdir -p cert

# generate the new subscriber CSR using pre-set CA.key & cert
openssl req -new -newkey "$SIG_ALG" -keyout /test/cert/subscriber.key -out /test/cert/subscriber.csr -nodes -subj "/O=test-subscriber/CN=$SUB_IP"

# generate the subscriber cert
openssl x509 -req -in /test/cert/subscriber.csr -out /test/cert/subscriber.crt -CA /test/CA.crt -CAkey /test/CA.key -CAcreateserial -days 365 \
    -extfile /test/cert-extensions.cnf -extensions client_cert

# modify file permissions
chmod 600 cert/*.key

# execute the mosquitto MQTT subscriber
exec mosquitto_sub -h "$BROKER_IP" -p 8883 -t test/sensor1 -q 0 -i "Client_sub" -d -v -C 1 \
    --tls-version tlsv1.3 --cafile /test/CA.crt \
    --cert /test/cert/subscriber.crt --key /test/cert/subscriber.key
