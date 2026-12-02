# nanix

A minimal Linux system: a Linux kernel and a static BusyBox, running entirely in RAM and booted in QEMU.

## What `build.sh` does

1. Downloads and builds Linux 5.15.226 using the default config (`make defconfig`).
2. Downloads and builds BusyBox 1.38.1 as a static binary, with `tc` disabled because it fails to build.
3. Creates an initramfs (`initrd.img`) containing BusyBox, a symlink for each applet, and an `/init` script. The script:
   - mounts `/sys`, `/proc` and `/dev`
   - lowers kernel log verbosity
   - starts a shell
   - powers off when you exit the shell
4. Boots the result with `qemu-system-x86_64 -kernel bzImage -initrd initrd.img`.

## Usage

```sh
sudo bash build.sh
```

The script needs root because it installs packages with `apt` (Debian/Ubuntu). Type `exit` in the shell to shut the VM down.

Nothing is saved between boots, because the root filesystem lives in RAM. The sources go in `src/`. The build outputs (`bzImage`, `initrd/`, `initrd.img`) and `src/` are not tracked by git.
