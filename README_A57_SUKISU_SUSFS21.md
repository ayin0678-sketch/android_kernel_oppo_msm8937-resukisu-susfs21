# OPPO A57 SukiSU-Ultra + SUSFS 2.1.0

## Integration target

- Device: OPPO A57 / 16061
- SoC: Qualcomm MSM8940 / MSM8937
- Kernel: Linux 4.9.337
- ROM target: LineageOS 21
- Root implementation: SukiSU-Ultra v4.1.2
- SUSFS version: v2.1.0
- Defconfig: `arch/arm64/configs/lineageos_A57_defconfig`

The kernel-side SUSFS v2.1.0 implementation and hooks are retained from the
previous A57 ReSukiSU build that reached `Image.gz-dtb`, booted on the phone,
and was recognized by its manager. Only the root implementation is changed to
the same SukiSU-Ultra revision used by
`XuexGao/android_kernel_oppo_msm8937:lineage-21-sukisu-susfs`.

## Pinned SukiSU source

- Repository: `https://github.com/SukiSU-Ultra/SukiSU-Ultra.git`
- Branch: `builtin`
- Commit: `b1d534bc41941b2c818d7a1a1dac341e4aabfc2d`

The `drivers/kernelsu` symlink points to `../KernelSU/kernel`. The build script
checks out the exact commit above instead of silently following a moving
branch. It then applies `patches/sukisu-a57-linux49-compat.patch` to backport
the newer SukiSU APIs used by that revision to the A57 Linux 4.9 tree.

## Enabled A57 options

```text
CONFIG_KALLSYMS_ALL=y
CONFIG_KSU=y
CONFIG_KSU_FEATURE_ADBROOT=y
# CONFIG_KSU_DEBUG is not set
# CONFIG_KPM is not set
CONFIG_KSU_SUSFS=y
CONFIG_KSU_SUSFS_SUS_PATH=y
CONFIG_KSU_SUSFS_SUS_MOUNT=y
CONFIG_KSU_SUSFS_SUS_KSTAT=y
CONFIG_KSU_SUSFS_SPOOF_UNAME=y
CONFIG_KSU_SUSFS_ENABLE_LOG=y
CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS=y
CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG=y
CONFIG_KSU_SUSFS_OPEN_REDIRECT=y
CONFIG_KSU_SUSFS_SUS_MAP=y
CONFIG_KSU_SUSFS_AUTO_ADD_SUS_KSU_DEFAULT_MOUNT=y
CONFIG_KSU_SUSFS_AUTO_ADD_SUS_BIND_MOUNT=y
CONFIG_KSU_SUSFS_TRY_UMOUNT=y
CONFIG_KSU_SUSFS_AUTO_ADD_TRY_UMOUNT_FOR_BIND_MOUNT=y
```

ReSukiSU-only options were removed from the A57 defconfig because they do not
exist in the pinned SukiSU Kconfig.

## Initialize and build

```bash
git submodule sync --recursive
git submodule update --init --recursive

CROSS_COMPILE_ARM32=arm-linux-gnueabi- \
OUT="$PWD/out/a57-sukisu-susfs21" \
JOBS=4 \
./build_a57_sukisu_susfs.sh
```

The script also checks `$HOME/zyc-clang/bin`. Explicit toolchain paths can be
provided when auto-detection is not suitable:

```bash
CLANG_BIN="$HOME/zyc-clang/bin" \
CROSS_COMPILE=/path/to/aarch64-linux-android- \
CROSS_COMPILE_ARM32=/path/to/arm-linux-androideabi- \
./build_a57_sukisu_susfs.sh
```

Expected outputs:

```text
out/a57-sukisu-susfs21/arch/arm64/boot/Image.gz-dtb
out/a57-sukisu-susfs21/SukiSU-v4.1.2-SUSFS-v2.1.0-OPPO-A57.zip
out/a57-sukisu-susfs21/build.log
```

AnyKernel3 limits the package to OPPO A57 identifiers `A57`, `a57`, `16061`,
`msm8940`, and `msm8937`; the R9s identifiers from the reference branch are
not used.
