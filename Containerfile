FROM archlinux:base-devel-20261122.0.629543 AS builder

ARG EMBY_VERSION
ARG EMBY_RELEASE=https://github.com/MediaBrowser/Emby.Releases/releases/download/${EMBY_VERSION}/embyserver-netcore_${EMBY_VERSION}.zip
ARG EMBY_DEB_RELEASE=https://github.com/MediaBrowser/Emby.Releases/releases/download/${EMBY_VERSION}/emby-server-deb_${EMBY_VERSION}_amd64.deb

# Framework dependent build of the server: runs on the shared .NET runtime
# from distroless-dotnet (the .deb ships a self-contained .NET 8 instead).
WORKDIR /extract/emby
RUN curl --silent --show-error --location \
    --retry 5 --retry-max-time 30 \
    --output emby.zip "${EMBY_RELEASE}" \
    && bsdtar xf emby.zip \
    && rm emby.zip \
    && test -f system/EmbyServer.dll

# Emby's own ffmpeg, ffprobe and ffdetect plus their private library tree
# (including their own glibc and loader, found via $ORIGIN/../lib), and the
# native libraries the server loads: SkiaSharp, libvips and sqlite.
WORKDIR /extract/deb
RUN curl --silent --show-error --location \
    --retry 5 --retry-max-time 30 \
    --output emby.deb "${EMBY_DEB_RELEASE}" \
    && bsdtar xf emby.deb data.tar.xz \
    && bsdtar xf data.tar.xz \
        ./opt/emby-server/bin \
        ./opt/emby-server/etc \
        ./opt/emby-server/lib \
        ./opt/emby-server/share \
        ./opt/emby-server/licenses \
    && rm emby.deb data.tar.xz \
    && cd opt/emby-server \
    && find bin -type f ! -exec sh -c 'head -c4 "$1" | grep -q ELF' _ {} \; -delete \
    && ln -s clinfo bin/emby-clinfo \
    && ln -s vainfo bin/emby-vainfo \
    && rm -fr etc/ssl lib/*-gdb.py \
    && mkdir -p /base/usr/lib \
    && cp -P lib/libSkiaSharp.so* lib/libvips.so* lib/libsqlite3.so* /base/usr/lib/ \
    && mv bin etc lib share licenses /extract/emby/

FROM ghcr.io/simons-containers/distroless-dotnet:11.0.1

ARG EMBY_VERSION

COPY --from=builder /base/usr/lib/ /usr/lib/
COPY --from=builder /extract/emby /opt/emby-server

COPY ./passwd /etc/passwd
COPY ./shadow /etc/shadow

# Emby targets net8.0, which is out of support: run it on the newer
# runtime provided by distroless-dotnet instead.
ENV DOTNET_ROLL_FORWARD=Major

# Environment normally set by Emby's shell launcher scripts, which are
# replaced by symlinks to the binaries they wrap (there is no shell).
ENV PATH="/opt/emby-server/bin:${PATH}"
ENV AMDGPU_IDS_PATH=/opt/emby-server/share/libdrm/amdgpu.ids
ENV FONTCONFIG_PATH=/opt/emby-server/etc/fonts
ENV LIBVA_DRIVERS_PATH=/opt/emby-server/lib/dri
ENV OCL_ICD_VENDORS=/opt/emby-server/etc/OpenCL/vendors
ENV PCI_IDS_PATH=/opt/emby-server/share/hwdata/pci.ids
ENV SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
ENV XDG_CACHE_HOME=/var/lib/emby/cache
ENV HOME=/var/lib/emby

# Picked up by the NVIDIA container toolkit to inject the driver's
# CUDA, NVENC and NVDEC libraries from the host.
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=compute,video,utility

USER emby

# Emby's ffmpeg binaries use a relative interpreter (lib/ld-linux-x86-64.so.2),
# so the working directory must stay /opt/emby-server.
WORKDIR /opt/emby-server

EXPOSE 8096 8920

ENTRYPOINT ["/opt/emby-server/system/EmbyServer", \
  "-programdata", "/var/lib/emby", \
  "-ffdetect", "/opt/emby-server/bin/ffdetect", \
  "-ffmpeg", "/opt/emby-server/bin/ffmpeg", \
  "-ffprobe", "/opt/emby-server/bin/ffprobe", \
  "-restartexitcode", "3"]

LABEL org.opencontainers.image.title="distroless emby"
LABEL org.opencontainers.image.description="distroless emby"
LABEL org.opencontainers.image.version="${EMBY_VERSION}"
LABEL org.opencontainers.image.source="https://github.com/simons-containers/distroless-emby"
LABEL org.opencontainers.image.volumes.data="/var/lib/emby"
