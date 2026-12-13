#!/bin/sh
# shellcheck disable=SC2034

profile_airgap() {
    profile_base

    title="Airgapped"
    desc="Secure baseline environment designed exclusively for offline operations. Includes a pre-packaged suite of utilities required to perform core standalone tasks without network access."

    image_ext="iso"
    output_format="iso"
    arch="x86_64"

    apkrepos="main community"
    apks="${apks} bash cryptsetup dmidecode font-terminus git gnupg gpm jq kbd-bkeymaps make shellcheck tpm2-tools tpm2-tss-tcti-device util-linux vim xorriso xz yq-go"
    apkovl="genapkovl-airgap.sh"

    hostname="airgap"
}
