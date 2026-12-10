ARG UBUNTU_VERSION=24.04
ARG OPENSSL_TAG=openssl-3.6.5
ARG LIBOQS_TAG=0.16.0
ARG OQSPROVIDER_TAG=0.12.0
ARG OPENVPN_TAG=v2.7.9
ARG INSTALLDIR=/opt/oqssa
ARG OPENVPNDIR=/home/openvpn
ARG KEM_ALGLIST=x25519_frodo640aes
ARG LIBOQS_BUILD_DEFINES="-DOQS_DIST_BUILD=ON"
ARG MAKE_DEFINES=-j4

# Stage 1: Build - Compile and assemble all necessary components and dependencies
FROM ubuntu:${UBUNTU_VERSION} AS intermediate

ARG OPENSSL_TAG
ARG LIBOQS_TAG
ARG OQSPROVIDER_TAG
ARG OPENVPN_TAG
ARG INSTALLDIR
ARG KEM_ALGLIST
ARG OPENVPNDIR
ARG LIBOQS_BUILD_DEFINES
ARG MAKE_DEFINES

ENV DEBIAN_FRONTEND=noninteractive
ENV PATH="${INSTALLDIR}/bin:${PATH}"
ENV LD_LIBRARY_PATH="${INSTALLDIR}/lib"
ENV OPENSSL_CONF="${INSTALLDIR}/ssl/openssl.cnf"
ENV OPENSSL_MODULES="${INSTALLDIR}/lib/ossl-modules"

# Install required build tools and system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
            build-essential perl libtool automake autoconf cmake ninja-build ca-certificates \
            pkg-config libcap-ng-dev \
            git net-tools liblzo2-dev \
             libpam0g-dev python3-docutils \
            libnl-3-dev libnl-genl-3-dev  \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Download and prepare source files needed for the build process
WORKDIR /opt
RUN git clone --depth 1 --branch ${LIBOQS_TAG} https://github.com/open-quantum-safe/liboqs && \
    git clone --depth 1 --branch ${OPENSSL_TAG} https://github.com/openssl/openssl.git && \
    git clone --depth 1 --branch ${OQSPROVIDER_TAG} https://github.com/open-quantum-safe/oqs-provider.git && \
    git clone --depth 1 --branch ${OPENVPN_TAG} https://github.com/OpenVPN/openvpn.git

# Build and install OpenSSL
WORKDIR /opt/openssl
RUN LDFLAGS="-Wl,-rpath,${INSTALLDIR}/lib" \
    ./config shared --prefix=${INSTALLDIR} --libdir=lib && \
    make ${MAKE_DEFINES} && make install_sw install_ssldirs

# Build liboqs against the OpenSSL installed above, not Ubuntu's OpenSSL.
WORKDIR /opt/liboqs/build
RUN cmake -G Ninja .. ${LIBOQS_BUILD_DEFINES} -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=${INSTALLDIR} -DCMAKE_INSTALL_LIBDIR=lib \
    -DCMAKE_PREFIX_PATH=${INSTALLDIR} -DOPENSSL_ROOT_DIR=${INSTALLDIR} && \
    ninja -j4 install

# Build, install, and configure the oqs-provider for OpenSSL integration
WORKDIR /opt/oqs-provider
RUN cmake -S . -B _build -DCMAKE_BUILD_TYPE=Release \
    -DOPENSSL_ROOT_DIR=${INSTALLDIR} -DCMAKE_PREFIX_PATH=${INSTALLDIR} && \
    cmake --build _build -j4 && \
    mkdir -p "${OPENSSL_MODULES}" && \
    cp _build/lib/oqsprovider.so "${OPENSSL_MODULES}/"

COPY openssl-oqs.cnf ${INSTALLDIR}/ssl/openssl.cnf
RUN sed -i "s|@KEM_ALGLIST@|${KEM_ALGLIST}|" "${OPENSSL_CONF}" && \
    openssl list -providers && \
    openssl list -providers | grep -q oqsprovider

# Build and install OpenVPN with the new OpenSSL
WORKDIR /opt/openvpn
RUN autoreconf -fi && \
    PKG_CONFIG_PATH="${INSTALLDIR}/lib/pkgconfig" \
    CPPFLAGS="-I${INSTALLDIR}/include" \
    LDFLAGS="-L${INSTALLDIR}/lib -Wl,-rpath,${INSTALLDIR}/lib" \
    ./configure --prefix=${INSTALLDIR} --disable-lz4 && \
    make ${MAKE_DEFINES} && make check && make install && \
    ldd "${INSTALLDIR}/sbin/openvpn" | grep "${INSTALLDIR}/lib/libssl.so"

# Stage 2: Runtime - Create a lightweight image with essential binaries and configurations
FROM ubuntu:${UBUNTU_VERSION}

ARG INSTALLDIR
ARG OPENVPNDIR

# Install essential runtime tools and libraries
RUN apt-get update && apt-get install -y --no-install-recommends \
    liblzo2-2 libnl-3-200 libnl-genl-3-200 libcap-ng0 \
    procps net-tools iputils-ping ca-certificates \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Create necessary directories
RUN mkdir -p ${OPENVPNDIR}

# Copy only the required contents from the intermediate stage
COPY --from=intermediate ${INSTALLDIR} ${INSTALLDIR}

# Set PATH to include OpenSSL and OpenVPN binaries
ENV PATH="${INSTALLDIR}/bin:${INSTALLDIR}/sbin:${PATH}"
ENV LD_LIBRARY_PATH="${INSTALLDIR}/lib"
ENV OPENSSL_CONF="${INSTALLDIR}/ssl/openssl.cnf"
ENV OPENSSL_MODULES="${INSTALLDIR}/lib/ossl-modules"

# Copy configuration files and scripts
COPY serverstart.sh ${INSTALLDIR}/bin
COPY clientstart.sh ${INSTALLDIR}/bin
COPY cert-extensions.cnf ${OPENVPNDIR}
COPY server.config ${OPENVPNDIR}
COPY client.config ${OPENVPNDIR}
COPY createcerts_and_config.sh ${INSTALLDIR}/bin

# Set working directory for the OpenVPN service
WORKDIR ${OPENVPNDIR}
CMD ["serverstart.sh"]
STOPSIGNAL SIGTERM
