# Disk and filesystem

nanix keeps its root filesystem on a virtual disk, `disk.img`, formatted as ext2. Files you create in the VM are still there after a reboot. This page explains what the kernel needs for that, how the disk is built and how the system boots from it.

## Kernel configuration

The kernel is built with `make defconfig`, the default x86_64 config. **That config already has everything needed to boot from an ext2 disk.** `build.sh` changes only one option: `CONFIG_INITRAMFS_SOURCE`.

These are the options involved, from the hardware up. All of them are set by `make defconfig` except the second.

| Option | Value | Why it is needed |
| --- | --- | --- |
| `CONFIG_BLK_DEV_INITRD` | `y` | Lets the kernel unpack an initramfs, which runs stage 1 of the boot. |
| `CONFIG_INITRAMFS_SOURCE` | path to `initramfs.cpio` | Builds the stage 1 initramfs into `bzImage`. **Set by `build.sh`.** |
| `CONFIG_BINFMT_ELF` | `y` | Runs normal Linux programs, such as BusyBox. |
| `CONFIG_BINFMT_SCRIPT` | `y` | Runs scripts that start with `#!`, so both `init` scripts can be shell scripts. |
| `CONFIG_SERIAL_8250`, `CONFIG_SERIAL_8250_CONSOLE` | `y` | Serial console. This is what `console=ttyS0` uses with `qemu -nographic`. |
| `CONFIG_ATA`, `CONFIG_ATA_SFF`, `CONFIG_ATA_BMDMA`, `CONFIG_ATA_PIIX` | `y` | Driver for the Intel PIIX IDE controller that QEMU emulates by default (`-drive ...,if=ide`). |
| `CONFIG_SCSI`, `CONFIG_BLK_DEV_SD` | `y` | Registers ATA disks as `/dev/sda`, `/dev/sdb`, and so on. |
| `CONFIG_BLOCK` | `y` | The block layer: disks as arrays of sectors with a cache in front. |
| `CONFIG_EXT4_FS` | `y` | The filesystem driver. |
| `CONFIG_EXT4_USE_FOR_EXT2` | `y` | Lets the ext4 driver mount ext2. `CONFIG_EXT2_FS` (the separate ext2 driver) is not set in defconfig. |
| `CONFIG_DEVTMPFS` | `y` | The kernel creates device nodes such as `/dev/sda` by itself when a driver finds a device. |
| `CONFIG_PROC_FS`, `CONFIG_SYSFS` | `y` | `/proc` and `/sys`, which stage 2 mounts. |

### Built in, not modules

The disk and filesystem drivers must be `=y` (built into `bzImage`), not `=m` (loadable modules). Modules are files on a filesystem. The kernel can't load the driver for the disk from that same disk. Real distros handle this by putting modules in the initramfs. nanix keeps it simpler: its initramfs has no modules.

### Checking your config

```sh
grep -E 'CONFIG_(ATA_PIIX|BLK_DEV_SD|EXT4_FS|EXT4_USE_FOR_EXT2|DEVTMPFS)=' \
    third_party/linux-5.15.226/.config
```

Each option should print `=y`. If one is missing or `=m`, fix it with `scripts/config --enable <NAME>` in the kernel folder, then run `make olddefconfig` and rebuild.

### Using a virtio disk instead (optional)

Virtio is a faster, paravirtualized disk interface. It is not in defconfig. To use it:

1. After `make defconfig`, run `make kvm_guest.config`. This adds `CONFIG_VIRTIO_PCI` and `CONFIG_VIRTIO_BLK`.
2. Start QEMU with `-drive file=disk.img,format=raw,if=virtio`.
3. The disk is now called `/dev/vda`, so change `/dev/sda` to `/dev/vda` in the stage 1 `init`.

## The disk image

`build.sh` creates the disk only if `disk.img` doesn't exist yet:

```sh
truncate -s 64M disk.img        # 64 MiB file of zeros: a blank virtual disk
mkfs.ext2 -d rootfs disk.img    # format as ext2 and copy rootfs/ into it
```

`mkfs.ext2` writes the ext2 structures:
- **Superblock**, at byte 1024: filesystem size, block size and the magic number `0xEF53`. The kernel checks that number when mounting.
- **Block groups:** each has a bitmap of used blocks, a bitmap of used inodes and an inode table.
- **Inode table:** one inode per file, holding its size, owner, permissions, timestamps and pointers to its data blocks. File names are not stored here.
- **Root directory**, inode 2. A directory is a list of `name → inode number` entries.
- **`lost+found`:** where `e2fsck` puts files it recovers after a crash. Keep it.

`-d rootfs` copies the `rootfs/` tree into the new filesystem. This needs no root access and no loop mount, and requires e2fsprogs 1.43 or newer.

ext2 has no journal. That makes it the simplest ext format to learn from, but a crash can leave it inconsistent. That's why stage 2 remounts `/` read-only before powering off (see below).

## How nanix boots

```
qemu
 └─ kernel
     ├─ unpacks the built-in initramfs into RAM and uses it as /
     ├─ opens /dev/console                    (initrd/dev/console)
     └─ runs /init                            stage 1, in RAM
         ├─ mount -t devtmpfs udev /dev       /dev/sda appears
         ├─ mount -t ext2 /dev/sda /newroot
         ├─ umount /dev
         └─ exec switch_root /newroot /sbin/init
               └─ /sbin/init                  stage 2, on disk
                   ├─ mount /dev, /proc and /sys
                   ├─ shell                   everything you change is saved
                   ├─ sync
                   ├─ mount -o remount,ro /
                   └─ poweroff -f
```

### Stage 1: initramfs (`initrd/`)

A small bootstrap built into `bzImage`. It contains BusyBox with only `sh`, `mount`, `umount` and `switch_root`, plus `/dev/console` and an empty `/newroot`.

- `/dev/console` must exist before devtmpfs is mounted. The kernel opens it to give `/init` its input and output.
- `switch_root` must be run with `exec`, so that it replaces the shell as PID 1. It refuses to run as any other process.
- `switch_root` deletes the initramfs files to free the RAM, moves the `/newroot` mount to `/`, `chroot`s into it and starts `/sbin/init`.
- BusyBox's `switch_root` doesn't move other mounts to the new root. That's why stage 1 unmounts `/dev` and stage 2 mounts it again.

### Stage 2: the disk (`rootfs/`)

The full system: all of BusyBox, `proctool`, and `/sbin/init`. `/dev`, `/proc` and `/sys` are empty directories, used as mount points.

At shutdown, `/` can't be unmounted while programs are still running from it. Instead, `sync` writes cached data to the disk and `mount -o remount,ro /` finishes all pending writes and marks the filesystem as clean. Without these two steps, `poweroff -f` could lose recent writes.

## Working with the disk

- **Reset to a fresh system:** delete `disk.img` and run `build.sh`. This erases everything saved in the VM.
- **Apply changes from `rootfs/`** (for example a new `proctool`): `build.sh` doesn't update an existing disk. Either reset it as above, or copy single files in while the VM is off:

  ```sh
  sudo mount -o loop disk.img /mnt
  sudo cp build/proctool /mnt/bin/
  sudo umount /mnt
  ```

- **Never mount `disk.img` on the host while the VM is running.** Two kernels caching the same filesystem will corrupt it.
- **Check the filesystem** while the VM is off: `e2fsck -f disk.img`.
