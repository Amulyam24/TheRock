#!/bin/bash
# Copyright 2022 The IREE Authors
#
# Licensed under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

set -euo pipefail

NINJA_VERSION="$1"

ARCH="$(uname -m)"
case "${NINJA_VERSION}:${ARCH}" in
    1.12.1:x86_64)
        NINJA_SHA256="6f98805688d19672bd699fbbfa2c2cf0fc054ac3df1f0e6a47664d963d530255"
        ;;
    1.12.1:ppc64le)
        # No prebuilt ppc64le binary is published; build the source release.
        NINJA_SHA256="821bdff48a3f683bc4bb3b6f0b5fe7b2d647cf65d52aeb63328c91a6c6df285a"
        NINJA_FROM_SOURCE=1
        ;;
    *)
        echo "Unsupported Ninja version/architecture: ${NINJA_VERSION}/${ARCH}" >&2
        exit 1
        ;;
esac

if [ "${NINJA_FROM_SOURCE:-0}" = "1" ]; then
    NINJA_ARCHIVE="ninja-${NINJA_VERSION}.tar.gz"
    curl --silent --fail --show-error --location \
        "https://github.com/ninja-build/ninja/archive/refs/tags/v${NINJA_VERSION}.tar.gz" \
        --output "${NINJA_ARCHIVE}"
    printf '%s  %s\n' "${NINJA_SHA256}" "${NINJA_ARCHIVE}" | sha256sum --check --strict

    mkdir -p src
    tar xzf "${NINJA_ARCHIVE}" --strip-components=1 -C src
    # Bootstrap with the python configure script; no existing ninja is needed.
    (cd src && python3 configure.py --bootstrap)
    install -m 0755 src/ninja /usr/local/bin/ninja
    ninja --version
    exit 0
fi

NINJA_ARCHIVE="ninja-${NINJA_VERSION}-linux.zip"
curl --silent --fail --show-error --location \
    "https://github.com/ninja-build/ninja/releases/download/v${NINJA_VERSION}/ninja-linux.zip" \
    --output "${NINJA_ARCHIVE}"

printf '%s  %s\n' "${NINJA_SHA256}" "${NINJA_ARCHIVE}" | sha256sum --check --strict

unzip "${NINJA_ARCHIVE}"
cp ninja /usr/local/bin
