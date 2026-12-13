# Container used to assemble ROCm RPMs on ppc64le from already-built artifacts.
#
# ppc64le counterpart of the ghcr.io/rocm/no_rocm_image_ubuntu24_04 image that
# multi_arch_build_native_linux_packages.yml uses for x86_64 packaging. It does
# not compile anything: the ROCm binaries come from the manylinux build image
# (build_manylinux_ppc64le.Dockerfile). This image only wraps them with
# rpmbuild, so the RPM spec template's Debian-style llvm-strip-20 /
# llvm-objcopy-20 tool names resolve here.
#
# It must be built on a ppc64le host (or via QEMU emulation), for example:
#   docker buildx build --platform linux/ppc64le \
#     --file dockerfiles/package_ubuntu24_04_ppc64le.Dockerfile dockerfiles/
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

######## Packaging tools ########
# The default apt sources use http://, and some build networks only allow
# outbound https. Switch to https; the base image has no ca-certificates, so
# bootstrap it with peer verification off (apt still checks package GPG
# signatures), then update normally.
#
# rpm:           rpmbuild
# file:          ELF / static archive identification for brp-strip scripts
# createrepo-c:  repodata/ generation (build_package_repo.py)
# patchelf:      RUNPATH -> RPATH conversion (runpath_to_rpath.py)
# llvm-20:       llvm-strip-20 / llvm-objcopy-20 referenced by rpm_specfile.j2
RUN sed -i 's|http://|https://|g' /etc/apt/sources.list.d/ubuntu.sources \
    && apt-get -o Acquire::https::Verify-Peer=false update \
    && apt-get -o Acquire::https::Verify-Peer=false install -y --no-install-recommends \
        ca-certificates \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        binutils \
        createrepo-c \
        file \
        git \
        llvm-20 \
        patchelf \
        python3 \
        python3-pip \
        python3-venv \
        rpm \
        sudo \
    && rm -rf /var/lib/apt/lists/*

######## Python packaging requirements ########
# Keep these pins in sync with the "Install Python requirements" step of
# multi_arch_build_native_linux_packages.yml.
ENV VIRTUAL_ENV=/opt/packaging-venv
RUN python3 -m venv "${VIRTUAL_ENV}"
ENV PATH="${VIRTUAL_ENV}/bin:${PATH}"
RUN pip install --no-cache-dir \
        pyelftools==0.33 \
        boto3==1.39.15 \
        jinja2==3.1.6 \
        pyzstd==0.19.1

######## GIT CONFIGURATION ########
# Workspace trees are mounted from the runner with a different owner.
RUN git config --global --add safe.directory '*'

# Runs as root like build_manylinux_ppc64le.Dockerfile: the self-hosted runner
# workspace and the staging directory are shared with that image's jobs.
# trivy:ignore:DS-0002
USER root
