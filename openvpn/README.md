# OpenVPN with post-quantum TLS

This demo builds OpenVPN against OpenSSL and [oqs-provider](https://github.com/open-quantum-safe/oqs-provider) with configurable KEM and signature algorithms for quantum-safe TLS 1.3 control-channel handshakes and mutual X.509 authentication. Experimental PQ algorithms (`x25519_frodo640aes` for key exchange and `mayo2` for certificates) are chosen as examples for the default configuration so that `oqs-provider` and `liboqs` are actively exercised. The VPN data channel uses OpenVPN's normal negotiated cipher; the post-quantum algorithms protect its TLS key exchange and authentication.

The `Dockerfile` pins tested releases of OpenVPN, OpenSSL, liboqs, and oqs-provider (see its `ARG` defaults). The test creates a temporary Docker network and certificate volume, starts both peers, checks their certificates, and pings the server through the tunnel.

## Build and test

On a Linux host with Docker and `/dev/net/tun` available, run from this directory:

```sh
docker build -t oqs-openvpn .
sh ./test.sh oqs-openvpn
```

The test accepts optional image, signature algorithm, and a single TLS group as arguments. It checks the negotiated group in the OpenVPN client log:

```sh
sh ./test.sh oqs-openvpn mayo2 x25519_frodo640aes
```

It removes the temporary containers, network, and certificate volume when it exits. If your account cannot access the Docker daemon, run both commands with the Docker permissions used on your machine.

The test has only been exercised on Linux. The dedicated CI workflow builds and tests on Linux x86_64 and arm64; macOS and Windows Docker hosts have not been tested.

See [USAGE.md](USAGE.md) for manual server and client commands.

## Build options

The Dockerfile accepts `OPENVPN_TAG`, `OPENSSL_TAG`, `LIBOQS_TAG`, `OQSPROVIDER_TAG`, `UBUNTU_VERSION`, `KEM_ALGLIST`, `LIBOQS_BUILD_DEFINES`, and `MAKE_DEFINES` as `--build-arg` values:

- `UBUNTU_VERSION`: Ubuntu base image tag used for the build and runtime stages (see the `Dockerfile` for the default).
- `OPENSSL_TAG`: Git tag or branch of [OpenSSL](https://github.com/openssl/openssl) to build (see the `Dockerfile` for the pinned default).
- `LIBOQS_TAG`: Git tag or branch of [liboqs](https://github.com/open-quantum-safe/liboqs) to build (see the `Dockerfile` for the pinned default).
- `OQSPROVIDER_TAG`: Git tag or branch of [oqs-provider](https://github.com/open-quantum-safe/oqs-provider) to build (see the `Dockerfile` for the pinned default).
- `OPENVPN_TAG`: Git tag or branch of [OpenVPN](https://github.com/OpenVPN/openvpn) to build (see the `Dockerfile` for the pinned default).
- `KEM_ALGLIST`: Colon-separated OpenSSL TLS group preference list used by OpenVPN when `TLS_GROUPS` is unset; defaults to `x25519_frodo640aes`.
- `LIBOQS_BUILD_DEFINES`: CMake options passed when building `liboqs` (for example `-DOQS_OPT_TARGET=generic`); defaults to `-DOQS_DIST_BUILD=ON` for portable builds. See [Customizing liboqs](https://github.com/open-quantum-safe/liboqs/wiki/Customizing-liboqs).
- `MAKE_DEFINES`: Flags passed to `make` during OpenSSL and OpenVPN builds; defaults to `-j4`.

For example, the integration workflow can use the current liboqs and provider branches with `--build-arg LIBOQS_TAG=main --build-arg OQSPROVIDER_TAG=main`. Check the provider's [algorithm list](https://github.com/open-quantum-safe/oqs-provider/blob/main/ALGORITHMS.md) before selecting another group or signature algorithm.

This image is an experimental demo, not a production VPN deployment. See the [liboqs limitations](https://github.com/open-quantum-safe/liboqs#limitations-and-security).
