# Alpine Airgap

Alpine Airgap builds a bootable, self-contained Alpine Linux ISO designed for offline or air-gapped environments. The image provides a minimal workstation environment with common command-line tools and an encrypted, volatile `/workspace` that is erased on shutdown or reboot.

## Requirements

Building requires:
- Linux (`x86_64`)
- Podman
- GNU Make
- Internet access during the build (to download Alpine packages and the `aports` repository)

## Build

Build the latest supported Alpine Linux version:
```sh
make
```

To build a specific Alpine Linux version:
```sh
ALPINE_TAG=3.20 make
```

The resulting ISO is written to the repository root:
```text
alpine-airgap-<version>-x86_64.iso
```

## Image Features

* Based on Alpine Linux (`x86_64`)
* Automatically logs in as the `airgap` user
* Preconfigured mount points for external media—simply run `mount /media/cdrom` or `mount /media/usb`
* Creates an encrypted in-memory workspace at `/workspace`

## Volatile Workspace

At boot, a 100 MiB encrypted volume is created in RAM using a random ephemeral key and mounted at `/workspace` (owned by the `airgap` user). 

On shutdown, the volume is unmounted and wiped. Rebooting or losing power permanently destroys its contents.

## Included Tools

The image includes common utilities for offline scripting, cryptography, and data handling:
* **Core & Dev:** `bash`, `git`, `make`, `vim`, `shellcheck`
* **Crypto & Auth:** `gnupg`, `openssh-client`, `openssl`
* **Data & Archives:** `jq`, `yq`, `xz`, `xorriso`
