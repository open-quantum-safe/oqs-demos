#!/bin/sh
set -eu

if [ "$#" -gt 3 ]; then
    echo 'Usage: sh test.sh [image] [signature-algorithm] [tls-group]' >&2
    exit 2
fi
image=${1:-oqs-mosquitto}
sigalg=${2:-mayo2}
group=${3:-frodo640aes}
case "$group" in
    '' | *[!A-Za-z0-9_-]* )
        echo 'The test requires one TLS group name (no colon-separated list).' >&2
        exit 2
        ;;
esac
case "$sigalg" in
    '' | *[!A-Za-z0-9_-]* )
        echo 'Invalid signature algorithm name.' >&2
        exit 2
        ;;
esac
sigalg_normalized=$(printf '%s' "$sigalg" | tr -cd '[:alnum:]' | tr '[:upper:]' '[:lower:]')
[ -n "$sigalg_normalized" ] || { echo 'Invalid signature algorithm name.' >&2; exit 2; }

if ! docker info >/dev/null 2>&1; then
    echo 'Docker daemon is unavailable; start Docker or check access to its socket.' >&2
    exit 1
fi
if ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "Docker image '$image' is missing; build it before running this test." >&2
    exit 1
fi
image_env=$(docker image inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$image")
if ! printf '%s\n' "$image_env" | grep -Fxq "SIG_ALG=$sigalg"; then
    echo "Image '$image' was not built with SIG_ALG=$sigalg; rebuild it or pass its signature as argument 2." >&2
    exit 1
fi

suffix="$(date +%s)-$$"
network="oqs-mosquitto-test-$suffix"
broker="oqs-mosquitto-broker-$suffix"
subscriber="oqs-mosquitto-subscriber-$suffix"
publisher="oqs-mosquitto-publisher-$suffix"

cleanup() {
    result=$?
    trap - 0
    if [ "$result" -ne 0 ]; then
        echo 'Mosquitto test failed; container logs:' >&2
        for container in "$broker" "$subscriber" "$publisher"; do
            docker logs "$container" >&2 || true
        done
    fi
    docker rm -f "$publisher" "$subscriber" "$broker" >/dev/null 2>&1 || true
    docker network rm "$network" >/dev/null 2>&1 || true
    exit "$result"
}
trap cleanup 0

docker network create "$network" >/dev/null
docker run -d --name "$broker" --network "$network" --network-alias broker \
    -e BROKER_IP=broker -e "TLS_GROUPS=$group" -e EXAMPLE=broker-start.sh "$image" >/dev/null

ready=false
for _ in $(seq 1 60); do
    if docker logs "$broker" 2>&1 | grep -q 'Opening ipv4 listen socket on port 8883'; then
        ready=true
        break
    fi
    if [ "$(docker inspect -f '{{.State.Running}}' "$broker" 2>/dev/null || true)" != true ]; then
        echo 'Broker exited before opening its TLS listener.' >&2
        exit 1
    fi
    sleep 1
done
[ "$ready" = true ] || { echo 'Broker did not open its TLS listener.' >&2; exit 1; }

docker exec "$broker" openssl list -providers | grep -q oqsprovider
docker exec "$broker" openssl verify -CAfile /test/CA.crt -purpose sslserver \
    -verify_hostname broker /test/cert/server.crt
for certificate in /test/CA.crt /test/cert/server.crt; do
    if ! docker exec "$broker" openssl x509 -in "$certificate" -noout -text | \
        grep -E 'Signature Algorithm:|Public Key Algorithm:' | \
        tr -cd '[:alnum:]' | tr '[:upper:]' '[:lower:]' | grep -Fq "$sigalg_normalized"; then
        echo "$certificate does not use $sigalg." >&2
        exit 1
    fi
done

docker run -d --name "$subscriber" --network "$network" \
    -e BROKER_IP=broker -e "TLS_GROUPS=$group" -e EXAMPLE=subscriber-start.sh "$image" >/dev/null

subscribed=false
for _ in $(seq 1 60); do
    if docker logs "$broker" 2>&1 | grep -q 'Received SUBSCRIBE from Client_sub'; then
        subscribed=true
        break
    fi
    if [ "$(docker inspect -f '{{.State.Running}}' "$subscriber" 2>/dev/null || true)" != true ]; then
        echo 'Subscriber exited before subscribing.' >&2
        exit 1
    fi
    sleep 1
done
[ "$subscribed" = true ] || { echo 'Subscriber did not subscribe.' >&2; exit 1; }

docker exec "$subscriber" openssl verify -CAfile /test/CA.crt -purpose sslclient \
    /test/cert/subscriber.crt

# Both peers allow only the selected group. A successful TLS 1.3 handshake
# therefore proves that this group was negotiated.
if ! handshake=$(docker exec "$subscriber" sh -c \
    'openssl s_client -connect broker:8883 -servername broker -tls1_3 -groups "$1" -CAfile /test/CA.crt -cert /test/cert/subscriber.crt -key /test/cert/subscriber.key -verify_return_error -verify_hostname broker -brief </dev/null' sh "$group" 2>&1); then
    printf '%s\n' "$handshake" >&2
    echo 'Post-quantum TLS handshake failed.' >&2
    exit 1
fi
if ! printf '%s\n' "$handshake" | grep -q 'Protocol version: TLSv1.3' ||
   ! printf '%s\n' "$handshake" | grep -q 'Verification: OK'; then
    printf '%s\n' "$handshake" >&2
    echo 'Post-quantum TLS handshake was not verified.' >&2
    exit 1
fi

timeout 60 docker run --name "$publisher" --network "$network" \
    -e BROKER_IP=broker -e "TLS_GROUPS=$group" -e EXAMPLE=publisher-start.sh "$image"

subscriber_status=$(timeout 60 docker wait "$subscriber")
[ "$subscriber_status" = 0 ] || { echo "Subscriber exited with status $subscriber_status." >&2; exit 1; }
docker logs "$subscriber" 2>&1 | grep -Fq 'test/sensor1 Hello world.'

echo "Mosquitto TLS 1.3 negotiated $group, verified $sigalg certificates, and delivered an MQTT message."
