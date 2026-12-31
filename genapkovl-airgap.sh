#!/bin/sh -e

HOSTNAME="$1"
if [ -z "$HOSTNAME" ]; then
    echo "usage: $0 hostname"
    exit 1
fi

cleanup() {
    rm -rf "$tmp"
}

makefile() {
    OWNER="$1"
    PERMS="$2"
    FILENAME="$3"
    mkdir -p "$(dirname "$FILENAME")"
    cat > "$FILENAME"
    chown "$OWNER" "$FILENAME"
    chmod "$PERMS" "$FILENAME"
}

rc_add() {
    mkdir -p "${tmp}/etc/runlevels/${2}"
    ln -sf /etc/init.d/"$1" "${tmp}/etc/runlevels/${2}/${1}"
}

tmp="$(mktemp -d)"
trap cleanup EXIT

makefile root:root 0644 "${tmp}/etc/hostname" <<EOF
$HOSTNAME
EOF

makefile root:root 0644 "${tmp}/etc/apk/world" <<"EOF"
alpine-base
bash
cryptsetup
dmidecode
doas
e2fsprogs
font-terminus
git
gnupg
gpm
jq
kbd-bkeymaps
make
openssh-client
openssl
setup-keymap
shellcheck
tpm2-tools
tpm2-tss-tcti-device
util-linux
vim
xorriso
xz
yq-go
EOF

rc_add devfs sysinit
rc_add hwdrivers sysinit
rc_add mdev sysinit
rc_add modloop sysinit
rc_add procfs sysinit
rc_add sysfs sysinit

rc_add bootmisc boot
rc_add consolefont boot
rc_add hostname boot
rc_add hwclock boot
rc_add localmount boot
rc_add modules boot
rc_add sysctl boot
rc_add urandom boot

rc_add gpm default
rc_add local default

rc_add killprocs shutdown
rc_add mount-ro shutdown

makefile root:root 0644 "${tmp}/etc/conf.d/consolefont" <<"EOF"
consolefont="ter-v32b.psf.gz"
EOF

makefile root:root 0644 "${tmp}/etc/conf.d/loadkmap" <<"EOF"
KEYMAP="/usr/share/bkeymaps/fi/fi-winkeys.bmap.gz"
EOF
rc_add loadkmap boot

cp -a "${ROOTFS}/etc/inittab" "${tmp}/etc/inittab"
sed -i -e 's/^tty1:.*$/tty1::respawn:\/sbin\/agetty --autologin airgap tty1 linux/' "${tmp}/etc/inittab"
sed -i -e 's/^tty\([2-9]\):/#tty\1:/' "${tmp}/etc/inittab"

cp -a "${ROOTFS}/etc/mdev.conf" "${tmp}/etc/mdev.conf"
sed -i '/^# fallback /i # tpm devices\ntpm[0-9]*\troot:airgap 660\ntpmrm[0-9]*\troot:airgap 660\n' "${tmp}/etc/mdev.conf"

for f in passwd group shadow ; do
    cp -a "${ROOTFS}/etc/${f}" "${tmp}/etc/${f}"
done
echo "airgap:x:1000:" >> "${tmp}/etc/group"
echo "airgap:x:1000:1000:Airgap User:/workspace:/bin/bash" >> "${tmp}/etc/passwd"
echo "airgap:::0:::::" >> "${tmp}/etc/shadow"
sed -i -e 's/^cdrom:.*:$/\0airgap/' "${tmp}/etc/group"

makefile root:root 0644 "${tmp}/etc/profile.d/timezone.sh" <<"EOF"
export TZ="UTC"
EOF

makefile root:root 0644 "${tmp}/etc/profile.d/prompt.sh" <<"EOF"
if [ "$(id -u)" != "0" ]; then
    export PS1='[\D{%Y-%m-%dT%H:%M:%SZ}] \h:\w\$ '
fi
EOF

makefile root:root 0644 "${tmp}/etc/fstab" <<"EOF"
/dev/cdrom     /media/cdrom   iso9660   noauto,user,ro,uid=1000,gid=1000   0 0
/dev/usbdisk   /media/usb     vfat      noauto,user,rw,uid=1000,gid=1000   0 0
EOF

mkdir -p "${tmp}/etc/local.d"
makefile root:root 0755 "${tmp}/etc/local.d/unmount-cdrom.start" <<"EOF"
#!/bin/sh

set -eu

if mountpoint -q /.modloop ; then
    LOOP_DEV="$(findmnt -o SOURCE -n /.modloop)"
    MODLOOP_SRC="$(cat "/sys/block/${LOOP_DEV#/dev/}/loop/backing_file")"
    if [ -f "$MODLOOP_SRC" ]; then
        BOOT_MNT="$(findmnt -o SOURCE -n -T "$MODLOOP_SRC")"
        cp -a "$MODLOOP_SRC" /lib/modloop.img
        umount /.modloop
        mount -o loop,ro /lib/modloop.img /.modloop
        umount "$BOOT_MNT"
    fi
fi
EOF

mkdir -p "${tmp}/etc/doas.d" "${tmp}/etc/profile.d"
makefile root:root 0600 "${tmp}/etc/doas.d/power.conf" <<"EOF"
permit nopass airgap as root cmd /sbin/poweroff
permit nopass airgap as root cmd /sbin/reboot
EOF
makefile root:root 0644 "${tmp}/etc/profile.d/power.sh" <<"EOF"
if [ "$(id -u)" != "0" ]; then
    alias poweroff="doas /sbin/poweroff"
    alias reboot="doas /sbin/reboot"
fi
EOF

makefile root:root 0600 "${tmp}/etc/doas.d/dmidecode.conf" <<"EOF"
permit nopass airgap as root cmd /usr/sbin/dmidecode
EOF
makefile root:root 0644 "${tmp}/etc/profile.d/dmidecode.sh" <<"EOF"
if [ "$(id -u)" != "0" ]; then
    alias dmidecode="doas /usr/sbin/dmidecode"
fi
EOF

mkdir -p /workspace
makefile root:root 0755 "${tmp}/etc/init.d/encrypted-workspace" <<"EOF"
#!/sbin/openrc-run

description="Manages volatile encrypted RAM workspace"

depend() {
    need localmount
    after bootmisc
}

start() {
    ebegin "Initializing encrypted RAM workspace"
    dd if=/dev/zero of=/run/workspace.img bs=1M count=100 status=none
    _loopdev="$(losetup -f)"
    losetup "$_loopdev" /run/workspace.img

    dd if=/dev/urandom bs=32 count=1 status=none | cryptsetup open --type plain "$_loopdev" encrypted-workspace --cipher aes-xts-plain64 --key-size 512 -d -
    mkfs.ext4 -q /dev/mapper/encrypted-workspace

    mkdir /workspace
    mount -t ext4 /dev/mapper/encrypted-workspace /workspace
    chown airgap:airgap /workspace
    chmod 0700 /workspace

    eend $?
}

stop() {
    ebegin "Tearing down encrypted RAM workspace"

    umount -l /workspace
    cryptsetup close encrypted-workspace
    losetup -d "$(losetup -a | awk -F: '/\/run\/workspace\.img$/ { print $1 }')"
    dd if=/dev/zero of=/run/workspace.img bs=1M count=10 status=none
    rm -f /run/workspace.img

    eend $?
}
EOF
rc_add encrypted-workspace boot

makefile root:root 0644 "${tmp}/etc/gitconfig" <<"EOF"
[user]
	email = sysadm+airgap@foo.sh
	name = Airgap User
EOF

makefile root:root 0644 "${tmp}/etc/motd" <<"EOF"

# ALPINE LINUX - VOLATILE WORKSTATION

 * Security:  All operations run entirely within volatile memory.
 * Workspace: Encrypted /workspace is automatically destroyed on poweroff.
 * Network:   Fully isolated airgapped host environment.

 WARNING: Any power loss, system reboot, or crash will permanently
          and instantly destroy all data residing within /workspace.

EOF

tar -c -C "$tmp" etc | gzip -9n > "${HOSTNAME}.apkovl.tar.gz"
