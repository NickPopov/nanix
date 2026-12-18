#!/bin/bash
set -e
ROOT_DIR=$(pwd)

KERNEL_VERSION=5.15.226
BUSYBOX_VERSION=1.38.0


mkdir -p third_party
cd third_party
#Busybox    
    BUSYBOX_TAR=busybox-$BUSYBOX_VERSION.tar.bz2
    if [ ! -f $BUSYBOX_TAR ]; then
        wget -O $BUSYBOX_TAR.part https://busybox.net/downloads/$BUSYBOX_TAR
        mv $BUSYBOX_TAR.part $BUSYBOX_TAR
    fi
    [ -d busybox-$BUSYBOX_VERSION ] || tar -xf $BUSYBOX_TAR
    cd busybox-$BUSYBOX_VERSION
        make defconfig
        sed -i 's/^# CONFIG_STATIC is not set$/CONFIG_STATIC=y/' .config
        sed -i 's/^CONFIG_TC=y$/# CONFIG_TC is not set/' .config
        make -j8
    cd ..
cd ..

#initrd
rm -rf initrd
mkdir -p initrd
cd initrd

    mkdir -p bin dev newroot
    [ -e dev/console ] || sudo mknod -m 600 dev/console c 5 1
    cp ../third_party/busybox-$BUSYBOX_VERSION/busybox bin/
    for prog in sh mount umount switch_root; do ln -sf busybox bin/$prog; done

    echo '#!/bin/sh' > init
    echo 'mount -t devtmpfs udev /dev' >> init
    echo 'mount -t ext2 /dev/sda /newroot' >> init
    echo 'umount /dev' >> init
    echo 'exec switch_root /newroot /sbin/init' >> init

    chmod +x init
    
    find . | cpio -o -H newc -R 0:0 > ../initramfs.cpio
    
cd ..

#proctool
make

#rootfs
mkdir -p rootfs
cd rootfs

    mkdir -p bin dev proc sys
    [ -e dev/console ] || sudo mknod -m 600 dev/console c 5 1
    cd bin
        cp ../../build/proctool ./
        cp ../../third_party/busybox-$BUSYBOX_VERSION/busybox ./
        for prog in $(./busybox --list); do
            ln -sf /bin/busybox ./$prog
        done
    cd ..

    mkdir -p sbin
    cd sbin

        echo '#!/bin/sh' > init
        echo 'mount -t devtmpfs udev /dev' >> init
        echo 'mount -t proc proc /proc' >> init
        echo 'mount -t sysfs sysfs /sys' >> init
        echo 'sysctl -w kernel.printk="2 4 1 7"' >> init
        echo 'setsid cttyhack /bin/sh' >> init
        echo 'sync' >> init
        echo 'mount -o remount,ro /' >> init
        echo 'poweroff -f' >> init

    cd ..

    chmod +x sbin/init

cd ..

#file system
[ -f disk.img ] || { truncate -s 64M disk.img; mkfs.ext2 -d rootfs disk.img; }

#Kernel
cd third_party
    KERNEL_MAJOR=$(echo $KERNEL_VERSION | sed 's/\([0-9]*\)[^0-9].*/\1/')
    KERNEL_TAR=linux-$KERNEL_VERSION.tar.xz
    if [ ! -f $KERNEL_TAR ]; then
        wget -O $KERNEL_TAR.part https://www.kernel.org/pub/linux/kernel/v$KERNEL_MAJOR.x/$KERNEL_TAR
        mv $KERNEL_TAR.part $KERNEL_TAR
    fi
    [ -d linux-$KERNEL_VERSION ] || tar -xf $KERNEL_TAR
    cd linux-$KERNEL_VERSION
        sudo apt install -y flex bison libssl-dev libelf-dev
        make defconfig
        scripts/config --set-str INITRAMFS_SOURCE "$ROOT_DIR/initramfs.cpio"
        make olddefconfig
        make -j"$(nproc)"
    cd ..
cd ..

cp third_party/linux-$KERNEL_VERSION/arch/x86_64/boot/bzImage ./


sudo apt install -y qemu-system-x86
qemu-system-x86_64 -kernel bzImage -nographic -append "console=ttyS0" \
    -drive file=disk.img,format=raw,if=ide

