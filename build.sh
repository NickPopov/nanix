#!/bin/bash
set -e

KERNEL_VERSION=5.15.226
BUSYBOX_VERSION=1.38.0


mkdir -p third_party
cd third_party

#Kernel
    KERNEL_MAJOR=$(echo $KERNEL_VERSION | sed 's/\([0-9]*\)[^0-9].*/\1/')
    wget https://www.kernel.org/pub/linux/kernel/v$KERNEL_MAJOR.x/linux-$KERNEL_VERSION.tar.xz
    tar -xf linux-$KERNEL_VERSION.tar.xz
    cd linux-$KERNEL_VERSION
        sudo apt install -y flex bison libssl-dev libelf-dev
        make defconfig
        make -j8
    cd ..

#Busybox    
    wget https://busybox.net/downloads/busybox-$BUSYBOX_VERSION.tar.bz2
    tar -xf busybox-$BUSYBOX_VERSION.tar.bz2
    cd busybox-$BUSYBOX_VERSION
        make defconfig
        sed -i 's/^# CONFIG_STATIC is not set$/CONFIG_STATIC=y/' .config
        sed -i 's/^CONFIG_TC=y$/# CONFIG_TC is not set/' .config
        make -j8
    cd ..
cd ..


cp third_party/linux-$KERNEL_VERSION/arch/x86_64/boot/bzImage ./

#proctool
cmake -S . -B build
cmake --build build

#initrd
mkdir -p initrd
cd initrd

    mkdir -p bin dev proc sys
    cd bin
        cp ../../build/proctool ./
        cp ../../third_party/busybox-$BUSYBOX_VERSION/busybox ./
        for prog in $(./busybox --list); do
            ln -sf /bin/busybox ./$prog
        done
    cd ..

    echo '#!/bin/sh' > init
    echo 'mount -t sysfs sysfs /sys' >> init
    echo 'mount -t proc proc /proc' >> init
    echo 'mount -t devtmpfs udev /dev' >> init
    echo 'sysctl -w kernel.printk="2 4 1 7"' >> init
    echo 'setsid cttyhack /bin/sh' >> init
    echo 'poweroff -f' >> init

    chmod +x init
    
    find . | cpio -o -H newc > ../initrd.img 

cd ..


sudo apt install -y qemu-system-x86
qemu-system-x86_64 -kernel bzImage -initrd initrd.img -nographic -append "console=ttyS0"

