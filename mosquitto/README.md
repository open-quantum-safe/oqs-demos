# Mosquitto with post-quantum TLS

This image builds [Eclipse Mosquitto](https://mosquitto.org/) against OpenSSL 3 and [oqs-provider](https://github.com/open-quantum-safe/oqs-provider). The broker and MQTT clients use TLS 1.3 with configurable key exchange and certificate signature algorithms. The default `frodo640aes` group and `mayo2` signature are experimental post-quantum examples that exercise oqs-provider and liboqs. The Dockerfile pins component releases in its `ARG` defaults.

## Build and test

From this directory:

```sh
docker build -t oqs-mosquitto .
sh ./test.sh oqs-mosquitto
```

The test creates a temporary Docker network, checks that `oqsprovider` loads, verifies the CA, broker, and subscriber certificates, completes a TLS 1.3 handshake with a single selected group and hostname verification, and checks MQTT delivery. It removes the containers and network on exit. The demo targets Linux Docker hosts; the dedicated CI workflow builds and tests on x86_64 and arm64.

If Docker reports `permission denied` for `/var/run/docker.sock`, run both commands with Docker access. For a standard rootful Docker installation, use:

```sh
sudo docker build -t oqs-mosquitto .
sudo sh ./test.sh oqs-mosquitto mayo2 frodo640aes
```

The test invokes `docker` internally, so prefixing only the build command with `sudo` is insufficient. If `sudo docker info` cannot connect either, check that the Docker daemon is running.

The optional test arguments are `image`, `signature algorithm`, and `TLS group`, in that order. The signature must match the image's `SIG_ALG` build argument because the demo CA is generated at build time. For example, after building with `--build-arg SIG_ALG=falcon512`, run `sh ./test.sh oqs-mosquitto falcon512 frodo640aes`.

See [USAGE.md](USAGE.md) for a manual publish/subscribe example.

## Build options

The Dockerfile accepts these `--build-arg` values. See the Dockerfile for pinned version defaults.

- `OPENSSL_TAG`, `LIBOQS_TAG`, `OQSPROVIDER_TAG`, `MOSQUITTO_TAG`: Git tags or branches of the corresponding source projects.
- `INSTALLDIR`: Installation prefix for the OpenSSL, liboqs, and oqs-provider stack; defaults to `/opt/oqssa`.
- `LIBOQS_BUILD_DEFINES`: CMake options for liboqs, defaulting to `-DOQS_DIST_BUILD=ON` for portable builds. See [Customizing liboqs](https://github.com/open-quantum-safe/liboqs/wiki/Customizing-liboqs).
- `KEM_ALGLIST`: Colon-separated OpenSSL TLS group list used as the image's default `TLS_GROUPS`; defaults to `frodo640aes`.
- `SIG_ALG`: Signature algorithm for the demo CA and broker/client certificates; defaults to `mayo2`.
- `MAKE_DEFINES`: Flags passed to `make` during the OpenSSL and Mosquitto builds; defaults to `-j4`.
- `BROKER_IP`, `PUB_IP`, `SUB_IP`: Default broker address and client certificate names; each can also be changed at container start. See [USAGE.md](USAGE.md).
- `EXAMPLE`: Default startup script; defaults to `broker-start.sh` and can be overridden at container start.

For example:

```sh
docker build --build-arg KEM_ALGLIST=frodo640aes --build-arg SIG_ALG=mayo2 -t oqs-mosquitto .
```

`KEM_ALGLIST` sets the image's default `TLS_GROUPS` value. `TLS_GROUPS` is a colon-separated OpenSSL group list that can be set on each running container without rebuilding the image. The test sets a single group on all peers, so its third argument can check that particular key exchange. `SIG_ALG` sets the algorithm used to generate the demo CA at build time and the broker/client certificates at container start. The selected algorithms must be supported by the chosen liboqs and oqs-provider versions.

OpenSSL 3.5+ provides standardized `mlkem*` and `mldsa*` algorithms in its default provider. Choosing those names uses OpenSSL's native implementation for the relevant operation; the default `frodo640aes` and `mayo2` choices exercise oqs-provider.

The CA private key is included in the image so the broker and client examples can issue certificates independently. This image is an experimental demo, not a production broker deployment. See the [liboqs limitations](https://github.com/open-quantum-safe/liboqs#limitations-and-security). Use your own certificate authority and key handling for real deployments.
