# nanix

A minimal Linux system: a Linux kernel and a static BusyBox, booted in QEMU from an ext2 disk image. Files you create in the VM are kept between boots. It includes `proctool`, a small C program for exploring how Linux processes work.

## What `build.sh` does

1. Downloads and builds BusyBox 1.38.0 as a static binary, with `tc` disabled because it fails to build.
2. Creates the stage 1 initramfs (`initrd/` → `initramfs.cpio`). It holds only BusyBox with `sh`, `mount`, `umount` and `switch_root`, and an `/init` script that:
   - mounts `/dev` so that the disk appears as `/dev/sda`
   - mounts `/dev/sda` on `/newroot`
   - switches to it with `switch_root` and runs `/sbin/init` from the disk
3. Builds `proctool` with `make` as a static binary.
4. Creates the root filesystem (`rootfs/`): BusyBox with a symlink for each applet, `proctool`, and a `/sbin/init` script that:
   - mounts `/dev`, `/proc` and `/sys`
   - lowers kernel log verbosity
   - starts a shell
   - when you exit the shell, writes everything to disk, remounts `/` read-only and powers off
5. If `disk.img` doesn't exist yet, creates a 64 MiB disk image and formats it as ext2 with the contents of `rootfs/`.
6. Downloads and builds Linux 5.15.226 using the default config (`make defconfig`), with `initramfs.cpio` built into the kernel image.
7. Boots it:

   ```sh
   qemu-system-x86_64 -kernel bzImage -nographic -append "console=ttyS0" \
       -drive file=disk.img,format=raw,if=ide
   ```

For how the disk and the two-stage boot work, and which kernel options they need, see [docs/filesystem.md](docs/filesystem.md).

## Usage

```sh
./build.sh
```

Run it as your normal user. It uses `sudo` itself to install packages with `apt` (Debian/Ubuntu) and to create `/dev/console`. `make`, a C compiler, `wget`, `cpio` and `e2fsprogs` must already be installed. Type `exit` in the shell to shut the VM down. To boot again without rebuilding, run only the `qemu-system-x86_64` command above.

`build.sh` never overwrites an existing `disk.img`, so your files survive rebuilds. It also means changes to `rootfs/` (such as a new `proctool`) don't reach the disk. To start over with a fresh system, delete `disk.img` and run `build.sh` again. This erases everything saved in the VM.

The kernel and BusyBox sources go in `third_party/`. That directory and the build outputs (`build/`, `bzImage`, `initrd/`, `initramfs.cpio`, `rootfs/`, `disk.img`) are not tracked by git.

## proctool

`proctool` demonstrates process basics such as `fork`, `waitpid`, zombies and orphans. The source is in `src/proctool.c`. It is installed in `/bin`, so you can run it directly from the VM's shell:

```sh
proctool <command>
```

| Command | What it does |
| --- | --- |
| `ps` | Lists all processes with their PID, parent PID, process group ID and session ID, using `/proc`. |
| `fork` | Forks a child that sleeps for 20 seconds and exits with code 42. The parent waits and prints the exit code. |
| `cow` | Changes a variable in the child after a fork. Both processes print the same virtual address, but the parent's value stays the same, because memory is copied on write. |
| `zombie` | Forks a child that exits immediately, while the parent waits 20 seconds before reaping it. Until then, the child is a zombie. |
| `orphan` | The parent exits right after the fork. The child prints its parent PID once a second for 5 seconds, showing that it gets a new parent (PID 1 in the VM). |
| `children <n>` | Forks `n` children (use 1 to 255) that each sleep for 1 to 10 seconds. The parent reports each one as it exits, or the signal that killed it. |

To see a zombie, run the command in the background and look for state `Z` in the BusyBox `ps` output:

```sh
proctool zombie &
ps -o pid,ppid,stat,args
```

You can also build and run `proctool` on its own, without the VM:

```sh
make
./build/proctool ps
```
