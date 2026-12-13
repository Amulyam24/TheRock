# ppc64le counterpart of build_manylinux_x86_64.Dockerfile. It must be built on a
# ppc64le host (or via QEMU emulation), for example:
#   docker buildx build --platform linux/ppc64le \
#     --file dockerfiles/build_manylinux_ppc64le.Dockerfile dockerfiles/
#
# Differences from the x86_64 image:
#   - No prebuilt ppc64le binaries exist for sccache, gh, or the Kitware CMake
#     installer, so sccache and gh are omitted and CMake comes from a PyPI wheel.
#   - ccache, ninja and rust are built from source / use ppc64le toolchains
#     (see the install_*.sh scripts).
#   - AWS CLI and DVC are omitted: ppc64le builds stage artifacts locally
#     (THEROCK_LOCAL_STAGING_DIR) and do not talk to S3.
FROM quay.io/pypa/manylinux_2_28_ppc64le@sha256:e569e94582043905a18777fe5c92dae1d41d49725c2fe84d225dad5b81ec794c

######## Python and CMake setup #######
# Prepend therock-tools to PATH
ENV PATH="/usr/local/therock-tools/bin:/opt/python/cp312-cp312/bin:${PATH}"

######## Pip Packages ########
RUN pip install --upgrade pip setuptools==69.1.1 wheel==0.46.2 && \
pip install CppHeaderParser==2.7.4 meson==1.7.0 tomli==2.2.1 PyYAML==6.0.2

######## CMake ########
# ppc64le uses the PyPI wheel, which is only published for 3.31.10.
WORKDIR /install-cmake
ENV CMAKE_VERSION="3.31.10"
COPY install_cmake.sh ./
RUN ./install_cmake.sh "${CMAKE_VERSION}" && rm -rf /install-cmake

######## Ninja ########
WORKDIR /install-ninja
ENV NINJA_VERSION="1.12.1"
COPY install_ninja.sh ./
RUN ./install_ninja.sh "${NINJA_VERSION}" && rm -rf /install-ninja

######## CCache ########
# No prebuilt ppc64le ccache exists, so install_ccache.sh builds it from source
# with CMake and Ninja. It must therefore come after both of them.
WORKDIR /install-ccache
COPY install_ccache.sh ./
RUN ./install_ccache.sh "4.12.1" && rm -rf /install-ccache

######## Installing Google test #######
WORKDIR /install-googletest
ENV GOOGLE_TEST_VERSION="1.16.0"
COPY install_googletest.sh ./
RUN ./install_googletest.sh "${GOOGLE_TEST_VERSION}" && rm -rf /install-googletest

######## Rust (rustup) ########
ENV RUSTUP_HOME="/usr/local/rustup"
ENV CARGO_HOME="/usr/local/cargo"
WORKDIR /install-rust
ENV RUST_VERSION="1.95.0"
COPY install_rust.sh ./
RUN ./install_rust.sh "${RUST_VERSION}" && rm -rf /install-rust

######## Yum Packages #######
# See the x86_64 Dockerfile for the rationale (gcc-toolset pin, no -devel
# packages besides the toolchain ones).
#
# The AlmaLinux mirrorlist hands back http:// mirrors, and the build network
# only allows outbound https. Use the https baseurl that ships commented out in
# each repo file, and fail early if it is not there.
#
# epel-release is not installed here (the x86_64 image does): every package
# below comes from the AlmaLinux BaseOS/AppStream repos, and EPEL's metalink
# also resolves to http mirrors.
RUN sed -i -e 's|^mirrorlist=|#mirrorlist=|' -e 's|^#[[:space:]]*baseurl=|baseurl=|' /etc/yum.repos.d/*.repo && \
    grep -rq '^baseurl=https://' /etc/yum.repos.d/ && \
    yum remove -y gcc-toolset* && \
    yum install -y \
      gcc-toolset-13-binutils \
      gcc-toolset-13-gcc \
      gcc-toolset-13-gcc-c++ \
      gcc-toolset-13-gcc-gfortran \
      gcc-toolset-13-libatomic-devel \
      gcc-toolset-13-libstdc++-devel \
      glibc-gconv-extra \
      vim-common \
      git-lfs \
    && yum install -y \
      openssl-devel \
      texinfo \
      flex \
    && yum clean all && \
    rm -rf /var/cache/yum

######## Enable GCC Toolset and verify ########
# Predefine variables to avoid Dockerfile linting warnings.
ENV LIBRARY_PATH=""
ENV LD_LIBRARY_PATH=""
ENV DEVTOOLSET_ROOTPATH="/opt/rh/gcc-toolset-13/root"
ENV PATH="/opt/rh/gcc-toolset-13/root/usr/bin:${PATH}"
ENV LIBRARY_PATH="/opt/rh/gcc-toolset-13/root/usr/lib64:/opt/rh/gcc-toolset-13/root/usr/lib:${LIBRARY_PATH}"
ENV LD_LIBRARY_PATH="/opt/rh/gcc-toolset-13/root/usr/lib64:/opt/rh/gcc-toolset-13/root/usr/lib:${LD_LIBRARY_PATH}"

RUN which gcc && gcc --version && \
    which g++ && g++ --version && \
    which clang++ || true

######## PatchELF ########
# Note: requires newer gcc toolset so after gcc activation
WORKDIR /install-patchelf
ENV PATCHELF_GIT_REF="d0f70eea5397606c486857e0a105e53ec123904a"
COPY install_patchelf.sh ./
RUN ./install_patchelf.sh "${PATCHELF_GIT_REF}" && rm -rf /install-patchelf

######## Shared Python Interpreters ########
# Build Python with --enable-shared for embedding (e.g., rocgdb).
WORKDIR /install-shared-pythons
COPY install_shared_pythons.sh ./
RUN ./install_shared_pythons.sh /tmp/python-build && rm -rf /install-shared-pythons /tmp/python-build

######## GIT CONFIGURATION ########
# See the x86_64 Dockerfile; disables strict ownership checks for mapped trees.
RUN git config --global --add safe.directory '*'

# This build image requires root for CI steps that install build dependencies.
# trivy:ignore:DS-0002
USER root
