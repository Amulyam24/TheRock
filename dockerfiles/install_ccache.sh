#!/bin/bash
# Copyright 2022 The IREE Authors
#
# Licensed under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

set -euo pipefail

CCACHE_VERSION="$1"

ARCH="$(uname -m)"
case "${CCACHE_VERSION}:${ARCH}" in
    4.12.1:x86_64)
        CCACHE_SHA256="742e6a6e17c0a060046874eece2949b221c228e1119698a4c6e0b096cbc87152"
        ;;
    4.12.1:ppc64le)
        # No prebuilt ppc64le binary is published; build the source release.
        CCACHE_SHA256="42e6c4b260cffd92dfa755e26390f45f5842e8c1a5f64f2b2e68adfbe82d1542"
        CCACHE_FROM_SOURCE=1
        ;;
    *)
        echo "Unsupported ccache version/architecture: ${CCACHE_VERSION}/${ARCH}" >&2
        exit 1
        ;;
esac

if [ "${CCACHE_FROM_SOURCE:-0}" = "1" ]; then
    CCACHE_ARCHIVE="ccache-${CCACHE_VERSION}.tar.xz"
    curl --silent --fail --show-error --location \
        "https://github.com/ccache/ccache/releases/download/v${CCACHE_VERSION}/${CCACHE_ARCHIVE}" \
        --output "${CCACHE_ARCHIVE}"
    printf '%s  %s\n' "${CCACHE_SHA256}" "${CCACHE_ARCHIVE}" | sha256sum --check --strict

    mkdir -p src
    tar xf "${CCACHE_ARCHIVE}" --strip-components=1 -C src
    # DEPS=DOWNLOAD fetches and builds ccache's third-party libraries instead of
    # requiring system packages; storage backends and tests are not needed.
    cmake -S src -B build -GNinja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr/local \
        -DDEPS=DOWNLOAD \
        -DREDIS_STORAGE_BACKEND=OFF \
        -DENABLE_TESTING=OFF \
        -DENABLE_DOCUMENTATION=OFF
    cmake --build build
    cmake --install build
    ccache --version
    exit 0
fi

CCACHE_ARCHIVE="ccache-${CCACHE_VERSION}-linux-${ARCH}.tar.xz"
curl --silent --fail --show-error --location \
    "https://github.com/ccache/ccache/releases/download/v${CCACHE_VERSION}/${CCACHE_ARCHIVE}" \
    --output "${CCACHE_ARCHIVE}"

printf '%s  %s\n' "${CCACHE_SHA256}" "${CCACHE_ARCHIVE}" | sha256sum --check --strict

tar xf "${CCACHE_ARCHIVE}"
cp ccache-${CCACHE_VERSION}-linux-${ARCH}/ccache /usr/local/bin
