# Running the Mosquitto demo manually

Build the image from the `mosquitto` directory. The commands below use this locally built image; they do not depend on a published image.

```sh
docker build -t oqs-mosquitto .
docker network create oqs-mosquitto-demo
```

Open three terminals. Start the broker in the first terminal:

```sh
docker run --name oqs-mosquitto-broker --network oqs-mosquitto-demo --network-alias broker \
  -e BROKER_IP=broker -e TLS_GROUPS=frodo640aes -e EXAMPLE=broker-start.sh \
  oqs-mosquitto
```

The broker listens on port 8883 and requires a client certificate. Its certificate has `broker` as a DNS subject alternative name. Start the subscriber in the second terminal:

```sh
docker run --name oqs-mosquitto-subscriber --network oqs-mosquitto-demo \
  -e BROKER_IP=broker -e TLS_GROUPS=frodo640aes -e EXAMPLE=subscriber-start.sh \
  oqs-mosquitto
```

Publish one message in the third terminal:

```sh
docker run --name oqs-mosquitto-publisher --network oqs-mosquitto-demo \
  -e BROKER_IP=broker -e TLS_GROUPS=frodo640aes -e EXAMPLE=publisher-start.sh \
  oqs-mosquitto
```

The subscriber should print `test/sensor1 Hello world.` and exit. The clients use the demo CA to verify the broker certificate and its `broker` hostname; the broker requires client certificates. All three containers use TLS 1.3. Docker DNS resolves `broker` on this network, so no fixed container IP addresses are needed.

Clean up before repeating the manual example:

```sh
docker rm -f oqs-mosquitto-publisher oqs-mosquitto-subscriber oqs-mosquitto-broker
docker network rm oqs-mosquitto-demo
```

## Choosing algorithms

`TLS_GROUPS` must be set on **all three** peers when you override the image default. It accepts a colon-separated OpenSSL group list and overrides the default from the `KEM_ALGLIST` build argument. To force one group, use a single name such as `frodo640aes`. A successful connection with several allowed groups does not establish which one was negotiated. Check supported group names in the [oqs-provider algorithm list](https://github.com/open-quantum-safe/oqs-provider/blob/main/ALGORITHMS.md); each peer must support at least one group in common.

The certificate signature algorithm is set by `SIG_ALG` when building the image. The default is `mayo2`. To use another supported signature, build a new image, then repeat the commands above with that image:

```sh
docker build --build-arg SIG_ALG=falcon512 -t oqs-mosquitto-falcon .
```

Use `oqs-mosquitto-falcon` in place of `oqs-mosquitto` in each run command. The image creates its demo CA at build time. Each running container creates its own certificate with the same signature algorithm. Changing `SIG_ALG` only at `docker run` time would leave the CA signed with the build-time algorithm. Use `docker run --rm oqs-mosquitto-falcon openssl list -signature-algorithms` to inspect available signature names.

To check a selected group and signature end to end, run the repeatable test from the `mosquitto` directory after building the image:

```sh
sh ./test.sh oqs-mosquitto-falcon falcon512 frodo640aes
```

The first argument is the image, the second is the signature used at build time, and the third is one TLS group. For the default build, `sh ./test.sh` uses `oqs-mosquitto`, `mayo2`, and `frodo640aes`. The test checks provider loading, certificate chain and purpose, broker hostname, a TLS 1.3 handshake restricted to the selected group, and MQTT delivery. It cleans up its own containers and network.

## Configuration and common errors

* `BROKER_IP` is the broker's DNS name or IPv4 address. Set it to the same reachable name on the broker and clients. It is included in the broker certificate as a subject alternative name. The examples use `broker` on a named Docker network.
* `PUB_IP` and `SUB_IP` set the publisher and subscriber certificate common names; they default to `publisher` and `subscriber`.
* `EXAMPLE` selects `broker-start.sh`, `subscriber-start.sh`, or `publisher-start.sh`. The image defaults to the broker script.
* **Certificate or hostname verification error:** Check that all containers use the same image and that the client `BROKER_IP` matches the name in the broker certificate. Recreate containers after changing `BROKER_IP`.
* **TLS handshake error with custom groups:** Give all peers a shared supported group. The test accepts one group so it can prove which one was negotiated.
* **Container name already in use:** Run the cleanup commands above before starting another manual demo.

## Demo key handling

The image contains the unencrypted demo CA private key so each container can issue a certificate independently. Anyone with access to the image can read that key. Keep this example on a trusted local network. [This demo is not fit for production use](https://github.com/open-quantum-safe/liboqs#limitations-and-security).
