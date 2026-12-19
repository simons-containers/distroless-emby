# Distroless Emby container

Bare-bones distroless Emby Server container image.

- Emby Server runs on the shared .NET runtime from `distroless-dotnet`. Emby targets .NET 8, which is out of support, so the image sets `DOTNET_ROLL_FORWARD=Major` to run it on the newer runtime.
- Transcoding uses Emby's own `ffmpeg`, `ffprobe` and `ffdetect`, taken unmodified from the official `.deb` together with their private library tree (VAAPI/QSV drivers, NVENC/NVDEC support).
- No shell, no package manager, no in-app updates: update by pulling a new image.

## Running

Mount the Emby data directory at `/var/lib/emby` and your media wherever you like.

```bash
docker run -d --name emby \
  -p 8096:8096 \
  -v ./data:/var/lib/emby \
  -v /path/to/media:/media:ro \
  ghcr.io/simons-containers/distroless-emby:latest
```

The container runs as uid/gid `1000`, so the data directory must be writable by it.

### Hardware transcoding

Hardware transcoding requires Emby Premiere.

NVIDIA (NVENC/NVDEC) needs the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/) on the host:

```bash
docker run -d --gpus all ... ghcr.io/simons-containers/distroless-emby:latest
```

With podman and CDI use `--device nvidia.com/gpu=all`. On Kubernetes with the GPU operator, request `nvidia.com/gpu: 1`.

Intel/AMD (VAAPI/QSV): pass through `/dev/dri` and add the group owning the render node:

```bash
docker run -d --device /dev/dri \
  --group-add "$(stat -c %g /dev/dri/renderD128)" \
  ... ghcr.io/simons-containers/distroless-emby:latest
```

### Restarts

Emby exits with code `3` when it wants to restart (for example after installing a plugin). Run the container with a restart policy (`--restart unless-stopped`, or the Kubernetes default) so it comes back.

## Building

| Arg | Description |
|---|---|
| `EMBY_VERSION` | Version of Emby Server to use |

Build container using build-args from versions.yaml:

```bash
docker build -t \
  distroless-emby:$(yq -r .emby versions.yaml) \
  $(yq -r 'to_entries | .[] | "--build-arg \(.key | ascii_upcase)_VERSION=\(.value)"' versions.yaml) -f Containerfile .
```

## License

Repository contents (e.g., `Containerfile`, build scripts, and configuration) are licensed under the **MIT License**.

Software included in built container images (such as **Emby Server**, **.NET**, **FFmpeg**, etc...) are provided under their respective upstream licenses and are not covered by the MIT license for this repository. Emby Server is proprietary software; see the licenses in `/opt/emby-server/licenses`.

## Acknowledgements

This project depends on a number of upstream components and data sources:

- **Emby Server** - Personal media server with apps on just about every device.  
  https://emby.media

- **.NET Runtime** – The open‑source, cross‑platform runtime and base class libraries for executing .NET applications.  
  https://dotnet.microsoft.com/

- **FFmpeg** - A complete, cross-platform solution to record, convert and stream audio and video (Emby's build).  
  https://ffmpeg.org

- **glibc** – GNU C Library providing the standard C runtime and POSIX interfaces used by most Linux systems.  
  https://www.gnu.org/software/libc/
