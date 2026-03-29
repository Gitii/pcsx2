# syntax=docker/dockerfile:1

ARG UBUNTU_VERSION=22.04
ARG LLVM_VERSION=17
ARG PATCHES_URL=https://github.com/PCSX2/pcsx2_patches/releases/latest/download
ARG LINUXDEPLOY_URL=https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-x86_64.AppImage
ARG LINUXDEPLOY_PLUGIN_QT_URL=https://github.com/linuxdeploy/linuxdeploy-plugin-qt/releases/download/continuous/linuxdeploy-plugin-qt-x86_64.AppImage
ARG APPIMAGETOOL_URL=https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage

FROM ubuntu:${UBUNTU_VERSION} AS base
ARG LLVM_VERSION
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
	ca-certificates \
	gnupg \
	software-properties-common \
	wget && \
	rm -rf /var/lib/apt/lists/*

RUN wget -qO- https://apt.llvm.org/llvm-snapshot.gpg.key > /etc/apt/trusted.gpg.d/apt.llvm.org.asc && \
	echo "deb http://apt.llvm.org/jammy/ llvm-toolchain-jammy-${LLVM_VERSION} main" > /etc/apt/sources.list.d/llvm.list && \
	apt-get update && apt-get install -y --no-install-recommends \
	aria2 \
	build-essential \
	ccache \
	clang-${LLVM_VERSION} \
	cmake \
	curl \
	extra-cmake-modules \
	file \
	git \
	gzip \
	libasound2-dev \
	libaio-dev \
	libcurl4-openssl-dev \
	libdbus-1-dev \
	libdecor-0-dev \
	libegl-dev \
	libevdev-dev \
	libfontconfig-dev \
	libfreetype-dev \
	libfuse2 \
	libgtk-3-dev \
	libgudev-1.0-dev \
	libharfbuzz-dev \
	libinput-dev \
	libopengl-dev \
	libopus-dev \
	libpcap-dev \
	libpipewire-0.3-dev \
	libpulse-dev \
	libssl-dev \
	libudev-dev \
	libva-dev \
	libvpl-dev \
	libvpl2 \
	libwayland-dev \
	libx11-dev \
	libx11-xcb-dev \
	libx264-dev \
	libxcb-composite0-dev \
	libxcb-cursor-dev \
	libxcb-damage0-dev \
	libxcb-glx0-dev \
	libxcb-icccm4-dev \
	libxcb-image0-dev \
	libxcb-keysyms1-dev \
	libxcb-present-dev \
	libxcb-randr0-dev \
	libxcb-render-util0-dev \
	libxcb-render0-dev \
	libxcb-shape0-dev \
	libxcb-shm0-dev \
	libxcb-sync-dev \
	libxcb-util-dev \
	libxcb-xfixes0-dev \
	libxcb-xinput-dev \
	libxcb-xkb-dev \
	libxcb1-dev \
	libxext-dev \
	libxkbcommon-x11-dev \
	libxrandr-dev \
	lld-${LLVM_VERSION} \
	llvm-${LLVM_VERSION} \
	nasm \
	ninja-build \
	patch \
	patchelf \
	perl \
	pkg-config \
	tar \
	xz-utils \
	zlib1g-dev && \
	rm -rf /var/lib/apt/lists/*

FROM base AS deps
WORKDIR /work

RUN mkdir -p /tmp/pcsx2/.github/workflows/scripts/linux /tmp/pcsx2/.github/workflows/scripts/common
COPY .github/workflows/scripts/linux/build-dependencies-qt.sh /tmp/pcsx2/.github/workflows/scripts/linux/
COPY .github/workflows/scripts/common/*.patch /tmp/pcsx2/.github/workflows/scripts/common/

RUN BUILD_FFMPEG=1 /tmp/pcsx2/.github/workflows/scripts/linux/build-dependencies-qt.sh /opt/pcsx2-deps

FROM base AS patches
ARG PATCHES_URL
WORKDIR /tmp

RUN aria2c -d /tmp -o patches.zip "${PATCHES_URL}/patches.zip"

FROM base AS appimage-tools
ARG LINUXDEPLOY_URL
ARG LINUXDEPLOY_PLUGIN_QT_URL
ARG APPIMAGETOOL_URL
WORKDIR /tools

RUN wget -O linuxdeploy-x86_64.AppImage "${LINUXDEPLOY_URL}" && \
	chmod +x linuxdeploy-x86_64.AppImage && \
	wget -O linuxdeploy-plugin-qt-x86_64.AppImage "${LINUXDEPLOY_PLUGIN_QT_URL}" && \
	chmod +x linuxdeploy-plugin-qt-x86_64.AppImage && \
	wget -O appimagetool-x86_64.AppImage "${APPIMAGETOOL_URL}" && \
	chmod +x appimagetool-x86_64.AppImage

FROM deps AS build
ARG LLVM_VERSION
ARG CMAKE_FLAGS=
WORKDIR /src

COPY . /src
COPY --from=patches /tmp/patches.zip /src/bin/resources/patches.zip

RUN cmake -B build -G Ninja \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON \
	-DCMAKE_PREFIX_PATH="/opt/pcsx2-deps" \
	-DCMAKE_C_COMPILER=clang-${LLVM_VERSION} \
	-DCMAKE_CXX_COMPILER=clang++-${LLVM_VERSION} \
	-DCMAKE_EXE_LINKER_FLAGS_INIT="-fuse-ld=lld" \
	-DCMAKE_MODULE_LINKER_FLAGS_INIT="-fuse-ld=lld" \
	-DCMAKE_C_COMPILER_LAUNCHER=ccache \
	-DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
	-DENABLE_SETCAP=OFF \
	-DDISABLE_ADVANCE_SIMD=TRUE \
	-DUSE_LINKED_FFMPEG=ON \
	-DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON \
	${CMAKE_FLAGS} && \
	ninja -C build && \
	ninja -C build unittests

FROM build AS appdir
ARG PCSX2_OUTPUT_NAME=PCSX2-linux-Qt-x64-appimage
WORKDIR /src
ENV APPIMAGE_EXTRACT_AND_RUN=1

COPY --from=appimage-tools /tools/linuxdeploy-x86_64.AppImage /src/linuxdeploy-x86_64.AppImage
COPY --from=appimage-tools /tools/linuxdeploy-plugin-qt-x86_64.AppImage /src/linuxdeploy-plugin-qt-x86_64.AppImage
COPY --from=appimage-tools /tools/appimagetool-x86_64.AppImage /src/appimagetool-x86_64.AppImage

RUN mkdir -p /out && \
	/src/.github/workflows/scripts/linux/appimage-qt.sh /src /src/build /opt/pcsx2-deps "${PCSX2_OUTPUT_NAME}" && \
	mv /src/PCSX2.AppDir /out/PCSX2.AppDir && \
	mv "/src/${PCSX2_OUTPUT_NAME}.AppImage" /out/PCSX2.AppImage

FROM scratch AS out-loose
COPY --from=appdir /out/PCSX2.AppDir /PCSX2.AppDir

FROM scratch AS out-appimage
COPY --from=appdir /out/PCSX2.AppImage /PCSX2.AppImage
