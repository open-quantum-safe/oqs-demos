# Running the OpenVPN demo manually

Build the image as shown in [README.md](README.md), then run these commands on a Linux Docker host. The server and client share demo certificates through a Docker volume. Both use the same Docker network so the client can resolve the server name. This example uses the locally built image; once an updated image is published, set `OQS_IMAGE=openquantumsafe/openvpn` to use the Docker Hub image.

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
```

Wait until the client log shows `Initialization Sequence Completed`, then check tunnel traffic:

```sh
docker exec "$OQS_CLIENT" ping -c 2 192.168.255.1
```

The successful ping crosses the OpenVPN tunnel. The server's tunnel address is `192.168.255.1`. To clean up:

```sh
docker rm -f "$OQS_CLIENT" "$OQS_SERVER"
docker network rm "$OQS_NETWORK"
docker volume rm "$OQS_DATA"
```

The certificate generator refuses to overwrite an existing certificate or configuration file. Use a fresh volume for another run, or remove the demo volume after stopping both containers.

## Configuration options

* `SERVERFQDN` (required for `createcerts_and_config.sh`): Hostname used as the server certificate CN and written into `client.config` as the `remote` target. Validated to contain only hostname characters (`A-Z`, `a-z`, `0-9`, `.`, `-`).
* `CLIENTFQDN` (required for `createcerts_and_config.sh`): Hostname used as the client certificate CN.
* `OQSSIGALG` (optional for `createcerts_and_config.sh`, default `mayo2`): Signature algorithm used to generate the CA, server, and client keys and certificates.
* `TLS_GROUPS` (optional for `serverstart.sh` and `clientstart.sh`): Colon-separated OpenSSL TLS group list passed to `openvpn --tls-groups`, overriding the `KEM_ALGLIST` default baked into `openssl.cnf`.

To avoid or fix common misconfigurations:

* **Missing files at startup (`Missing /etc/openvpn/...`):** Run `createcerts_and_config.sh` in the shared volume before starting `serverstart.sh` or `clientstart.sh`.
* **Existing files (`Refusing to overwrite existing ...`):** Remove and recreate the Docker volume (`docker volume rm "$OQS_DATA"`) before regenerating certificates or switching `OQSSIGALG`.
* **Unsupported algorithm names:** Run `docker run --rm "$OQS_IMAGE" openssl list -signature-algorithms` for `OQSSIGALG` or `docker run --rm "$OQS_IMAGE" openvpn --show-groups` for `TLS_GROUPS`.
* **Handshake failures with custom groups:** Ensure both the server and client share at least one mutually supported group in `TLS_GROUPS`.

## Choosing algorithms

`OQSSIGALG` controls certificate generation; the default is `mayo2`. To try another supported `oqs-provider` signature algorithm, set it on the certificate-generation `docker run` command before the image name—for example, add `-e OQSSIGALG=falcon512` to the command above—and use a fresh volume so the generator creates new certificates.

> [!NOTE]
> Standardized NIST algorithms such as `mldsa*` and `mlkem*` are implemented natively by OpenSSL 3.5+ in its `default` provider, which is activated ahead of `oqsprovider` in `openssl.cnf`. Selecting those algorithms exercises OpenSSL's built-in implementation and automatically bypasses `oqs-provider` and `liboqs` for that operation.

`TLS_GROUPS` overrides the group list on **both** running peers. Without it, OpenVPN uses the image's OpenSSL default, set by the `KEM_ALGLIST` build argument (`x25519_frodo640aes` unless changed). Group names must be supported by the selected OpenSSL and oqs-provider versions; see the provider's [algorithm list](https://github.com/open-quantum-safe/oqs-provider/blob/main/ALGORITHMS.md).

To allow a list of groups, set the same colon-separated value on both peers. After the quick start, remove its two containers but keep the network and certificate volume, then run:

```sh
docker rm -f "$OQS_CLIENT" "$OQS_SERVER"
OQS_GROUPS=x25519_frodo640aes:p521_mlkem1024

docker run -d --name "$OQS_SERVER" --network "$OQS_NETWORK" \
  -v "$OQS_DATA:/etc/openvpn" --cap-add=NET_ADMIN --device /dev/net/tun \
  -e "TLS_GROUPS=$OQS_GROUPS" "$OQS_IMAGE"

docker run -d --name "$OQS_CLIENT" --network "$OQS_NETWORK" \
  -v "$OQS_DATA:/etc/openvpn" --cap-add=NET_ADMIN --device /dev/net/tun \
  -e "TLS_GROUPS=$OQS_GROUPS" "$OQS_IMAGE" clientstart.sh
```

A successful connection with a list does **not** by itself establish which group was negotiated. [OpenVPN 2.7 reports the chosen group](https://community.openvpn.net/PQCryptoOpenVPN) in its control-channel log. After the client connects, inspect it with:

```sh
docker logs "$OQS_CLIENT" 2>&1 | grep 'key agreement:'
```

The line also reports the TLS version. To force one post-quantum group, allow only that group on both peers. The repeatable test does this, checks the logged TLS 1.3 group, and checks tunnel traffic:

```sh
sh ./test.sh "$OQS_IMAGE" mayo2 x25519_frodo640aes
```

Here, the second argument sets the signature algorithm (`OQSSIGALG`, passed explicitly as `mayo2` here and also the default if omitted) and the third sets the TLS group (`x25519_frodo640aes`); replace either argument to test other supported algorithms. The test uses a new certificate volume for each run and removes it afterwards. To see which groups the image makes available, run `docker run --rm "$OQS_IMAGE" openvpn --show-groups`. This lists supported groups; it does not report the group negotiated by an existing connection. The configurations require TLS 1.3 and validate distinct server and client certificate purposes; the client also checks the server certificate's common name against its configured server name, while the OpenVPN data channel continues to use its negotiated symmetric cipher.

## Disclaimer

[THIS IS NOT FIT FOR PRODUCTION USE](https://github.com/open-quantum-safe/liboqs#limitations-and-security).

The demo CA key has no password and is accessible to anyone with access to the Docker volume. Protect the volume if you keep it, and do not use these demo certificates in a production VPN.
