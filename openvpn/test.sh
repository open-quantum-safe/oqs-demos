#!/bin/sh
set -eu

image=${1:-oqs-openvpn}
sigalg=${2:-mayo2}
group=${3:-x25519_frodo640aes}
case "$group" in
    *:*)
        echo 'The integration test accepts one TLS group so it can check the negotiated group exactly' >&2
        exit 2
        ;;
esac
suffix="$(date +%s)-$$"
volume="oqs-openvpn-data-$suffix"
network="oqs-openvpn-net-$suffix"
server="oqs-openvpn-server-$suffix"
client="oqs-openvpn-client-$suffix"

if ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "Docker image '$image' is missing; build it before running this test" >&2
    exit 1
fi

cleanup() {
    result=$?
    trap - 0
    if [ "$result" -ne 0 ]; then
        echo 'OpenVPN test failed; server and client logs:' >&2
        docker logs "$server" >&2 || true
        docker logs "$client" >&2 || true
    fi
    docker rm -f "$client" "$server" >/dev/null 2>&1 || true
    docker network rm "$network" >/dev/null 2>&1 || true
    docker volume rm "$volume" >/dev/null 2>&1 || true
    exit "$result"
}
trap cleanup 0

docker volume create "$volume" >/dev/null
docker network create "$network" >/dev/null

docker run --rm -v "$volume:/config/openvpn" \
    -e "OQSSIGALG=$sigalg" -e "SERVERFQDN=$server" -e "CLIENTFQDN=$client" \
    "$image" sh -c 'cd /config/openvpn && createcerts_and_config.sh'

docker run --rm -v "$volume:/config/openvpn" "$image" sh -c \
    'openssl list -providers | grep oqsprovider && \
     openssl verify -CAfile /config/openvpn/ca_cert.crt -purpose sslserver /config/openvpn/server_cert.crt && \
     openssl verify -CAfile /config/openvpn/ca_cert.crt -purpose sslclient /config/openvpn/client_cert.crt'

docker run -d --name "$server" --network "$network" \
    -v "$volume:/etc/openvpn" --cap-add=NET_ADMIN --device /dev/net/tun \
    -e "TLS_GROUPS=$group" "$image" >/dev/null
docker run -d --name "$client" --network "$network" \
    -v "$volume:/etc/openvpn" --cap-add=NET_ADMIN --device /dev/net/tun \
    -e "TLS_GROUPS=$group" "$image" clientstart.sh >/dev/null

# Poll up to 90s (45 * 2s) so slow or emulated CI runners can finish, exiting as soon as the tunnel passes traffic.
max_attempts=45
poll_interval=2
attempt=0
while [ "$attempt" -lt "$max_attempts" ]; do
    if docker logs "$server" 2>&1 | grep -q 'Initialization Sequence Completed' && \
       docker logs "$client" 2>&1 | grep -q 'Initialization Sequence Completed' && \
       docker logs "$client" 2>&1 | grep -Fq 'Control Channel: TLSv1.3' && \
       docker logs "$client" 2>&1 | grep -Fiq "key agreement: $group" && \
       docker exec "$client" ping -c 1 -W 2 192.168.255.1 >/dev/null 2>&1; then
        echo "OpenVPN TLS 1.3 negotiated $group, verified $sigalg certificates, and passed tunnel traffic."
        exit 0
    fi
    if [ "$(docker inspect -f '{{.State.Running}}' "$server" 2>/dev/null || true)" != true ] || \
       [ "$(docker inspect -f '{{.State.Running}}' "$client" 2>/dev/null || true)" != true ]; then
        echo 'OpenVPN server or client exited before tunnel traffic succeeded' >&2
        exit 1
    fi
    attempt=$((attempt + 1))
    sleep "$poll_interval"
done

echo 'Timed out waiting for OpenVPN initialization and tunnel traffic' >&2
exit 1
