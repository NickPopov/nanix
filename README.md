# nanix

A minimal Linux system: a Linux kernel and a static BusyBox, running entirely in RAM and booted in QEMU. It includes `proctool`, a small C program for exploring how Linux processes work.

## What `build.sh` does

1. Downloads and builds Linux 5.15.226 using the default config (`make defconfig`).
2. Downloads and builds BusyBox 1.38.0 as a static binary, with `tc` disabled because it fails to build.
3. Builds `proctool` with CMake as a static binary.
4. Creates an initramfs (`initrd.img`) containing BusyBox, `proctool`, a symlink for each applet, and an `/init` script. The script:
   - mounts `/sys`, `/proc` and `/dev`
   - lowers kernel log verbosity
   - starts a shell
   - powers off when you exit the shell
5. Boots the result with `qemu-system-x86_64 -kernel bzImage -initrd initrd.img`.

## Usage

```sh
sudo bash build.sh
```

The script needs root because it installs packages with `apt` (Debian/Ubuntu). CMake 3.20 or newer and a C compiler must already be installed. Type `exit` in the shell to shut the VM down.

Nothing is saved between boots, because the root filesystem lives in RAM. The kernel and BusyBox sources go in `third_party/`. That directory and the build outputs (`build/`, `bzImage`, `initrd/`, `initrd.img`) are not tracked by git.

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
cmake -S . -B build
cmake --build build
./build/proctool ps
```
