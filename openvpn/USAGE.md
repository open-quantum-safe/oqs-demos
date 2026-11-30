# Running the OpenVPN demo manually

Build the image as shown in [README.md](README.md), then run these commands on a Linux Docker host. The server and client share demo certificates through a Docker volume. Both use the same Docker network so the client can resolve the server name.

```sh
OQS_IMAGE=oqs-openvpn
OQS_DATA=oqs-openvpn-demo-data
OQS_NETWORK=oqs-openvpn-demo-net
OQS_SERVER=oqsopenvpnserver
OQS_CLIENT=oqsopenvpnclient

docker volume create "$OQS_DATA"
docker network create "$OQS_NETWORK"

docker run --rm -v "$OQS_DATA:/config/openvpn" \
  -e "SERVERFQDN=$OQS_SERVER" -e "CLIENTFQDN=$OQS_CLIENT" \
  "$OQS_IMAGE" sh -c 'cd /config/openvpn && createcerts_and_config.sh'

docker run -d --name "$OQS_SERVER" --network "$OQS_NETWORK" \
  -v "$OQS_DATA:/etc/openvpn" --cap-add=NET_ADMIN --device /dev/net/tun \
  "$OQS_IMAGE"

docker run -d --name "$OQS_CLIENT" --network "$OQS_NETWORK" \
  -v "$OQS_DATA:/etc/openvpn" --cap-add=NET_ADMIN --device /dev/net/tun \
  "$OQS_IMAGE" clientstart.sh

docker logs "$OQS_CLIENT"
docker exec "$OQS_CLIENT" ping -c 2 192.168.255.1
```

The successful ping crosses the OpenVPN tunnel. The server's tunnel address is `192.168.255.1`. To clean up:

```sh
docker rm -f "$OQS_CLIENT" "$OQS_SERVER"
docker network rm "$OQS_NETWORK"
docker volume rm "$OQS_DATA"
```

The certificate generator refuses to overwrite an existing certificate or configuration file. Use a fresh volume for another run, or remove the demo volume after stopping both containers. It creates a CA key in the volume without a passphrase, so keep this example's volume private.

## Choosing algorithms

`OQSSIGALG` controls certificate generation; the default is `mayo2`. Set it on the certificate-generation `docker run` command, for example `-e OQSSIGALG=mldsa65`, before the image name.

`TLS_GROUPS` controls the group list on **both** running peers; the default is `x25519_frodo640aes`. To choose a different provider group, add the same `-e TLS_GROUPS=<group>` option to both server and client `docker run` commands. The Docker image also configures its OpenSSL default group through the `KEM_ALGLIST` build argument. See the provider's [algorithm list](https://github.com/open-quantum-safe/oqs-provider/blob/main/ALGORITHMS.md) for supported names.

The configurations require TLS 1.3 and validate distinct server and client certificate purposes. `mayo2` is used to sign demo certificates; it does not replace the OpenVPN data channel cipher.
