#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${OUT:-$ROOT/out/a57-ksunext}"
DEFCONFIG="${DEFCONFIG:-lineageos_A57_defconfig}"
JOBS="${JOBS:-$(nproc)}"

KSU_COMMIT="fc33995cedc5e0ebf719745c71fe15e78694260f"
KSU_URL="https://github.com/KernelSU-Next/KernelSU-Next.git"
KSU_DIR="$ROOT/KernelSU-Next"
LOG="$OUT/build.log"

die() {
	echo "ERROR: $*" >&2
	exit 1
}

prepare_ksu() {
	if ! git -C "$KSU_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
		if git -C "$ROOT" config --file .gitmodules --get-regexp \
			'^submodule\.KernelSU-Next\.path$' >/dev/null 2>&1; then
			git -C "$ROOT" submodule update --init --recursive KernelSU-Next
		else
			[[ ! -e "$KSU_DIR" ]] ||
				die "$KSU_DIR exists but is not a valid Git repository."
			git clone --filter=blob:none "$KSU_URL" "$KSU_DIR"
		fi
	fi

	if ! git -C "$KSU_DIR" cat-file -e "$KSU_COMMIT^{commit}" 2>/dev/null; then
		git -C "$KSU_DIR" fetch origin "$KSU_COMMIT"
	fi

	if [[ "$(git -C "$KSU_DIR" rev-parse HEAD)" != "$KSU_COMMIT" ]]; then
		[[ -z "$(git -C "$KSU_DIR" status --porcelain)" ]] ||
			die "KernelSU-Next contains local changes on another revision."
		git -C "$KSU_DIR" checkout --detach "$KSU_COMMIT"
	fi

	[[ -f "$KSU_DIR/kernel/Kbuild" ]] ||
		die "KernelSU-Next source is incomplete at $KSU_DIR."

	# Linux 4.9 的 kvfree/vfree/kfree 接收 const void *。
	# 让 KernelSU-Next 回退实现保持相同的函数签名。
	compat_h="$KSU_DIR/kernel/compat/kernel_compat.h"
	if grep -qF 'static inline void ksu_kvfree(void *buf)' "$compat_h"; then
		sed -i 's/static inline void ksu_kvfree(void \*buf)/static inline void ksu_kvfree(const void *buf)/' \
			"$compat_h"
	fi
	grep -qF 'static inline void ksu_kvfree(const void *buf)' "$compat_h" ||
		die "Unexpected ksu_kvfree declaration in $compat_h."

	if [[ -L "$ROOT/drivers/kernelsu" ]]; then
		ln -sfn ../KernelSU-Next/kernel "$ROOT/drivers/kernelsu"
	elif [[ -f "$ROOT/drivers/kernelsu" ]] &&
		[[ "$(cat "$ROOT/drivers/kernelsu")" == "../KernelSU-Next/kernel" ]]; then
		rm -f "$ROOT/drivers/kernelsu"
		ln -s ../KernelSU-Next/kernel "$ROOT/drivers/kernelsu"
	else
		die "drivers/kernelsu must point to ../KernelSU-Next/kernel."
	fi

	echo "KernelSU-Next source: $(git -C "$KSU_DIR" rev-parse HEAD)"
}

find_clang_bin() {
	local candidate
	for candidate in \
		"${CLANG_BIN:-}" \
		"${TOOLCHAIN:-}/bin" \
		"$HOME/zyc-clang/bin" \
		"$ROOT/toolchain/clang/bin" \
		"$ROOT/toolchains/clang/bin" \
		"$ROOT/clang/bin" \
		"$HOME/toolchains/clang/bin" \
		"$HOME/clang/bin"; do
		[[ -n "$candidate" && -x "$candidate/clang" ]] && {
			echo "$candidate"
			return 0
		}
	done
	command -v clang >/dev/null 2>&1 && dirname "$(command -v clang)"
}

find_cross_prefix() {
	local prefix candidate
	if [[ -n "${CROSS_COMPILE:-}" && -x "${CROSS_COMPILE}gcc" ]]; then
		echo "$CROSS_COMPILE"
		return 0
	fi
	for candidate in \
		"$ROOT/toolchain/aarch64-linux-android-4.9/bin/aarch64-linux-android-" \
		"$ROOT/toolchains/aarch64-linux-android-4.9/bin/aarch64-linux-android-" \
		"$ROOT/aarch64-linux-android-4.9/bin/aarch64-linux-android-" \
		"$HOME/toolchains/aarch64-linux-android-4.9/bin/aarch64-linux-android-"; do
		[[ -x "${candidate}gcc" ]] && {
			echo "$candidate"
			return 0
		}
	done
	for prefix in aarch64-linux-android- aarch64-linux-gnu-; do
		command -v "${prefix}gcc" >/dev/null 2>&1 && {
			command -v "${prefix}gcc" | sed 's/gcc$//'
			return 0
		}
	done
	return 1
}

find_arm32_prefix() {
	local prefix candidate
	if [[ -n "${CROSS_COMPILE_ARM32:-}" ]] &&
		command -v "${CROSS_COMPILE_ARM32}gcc" >/dev/null 2>&1; then
		echo "$CROSS_COMPILE_ARM32"
		return 0
	fi
	for candidate in \
		"$ROOT/toolchain/arm-linux-androideabi-4.9/bin/arm-linux-androideabi-" \
		"$ROOT/toolchains/arm-linux-androideabi-4.9/bin/arm-linux-androideabi-" \
		"$ROOT/arm-linux-androideabi-4.9/bin/arm-linux-androideabi-" \
		"$HOME/toolchains/arm-linux-androideabi-4.9/bin/arm-linux-androideabi-"; do
		[[ -x "${candidate}gcc" ]] && {
			echo "$candidate"
			return 0
		}
	done
	for prefix in arm-linux-gnueabi- arm-linux-gnueabihf- arm-linux-androideabi-; do
		command -v "${prefix}gcc" >/dev/null 2>&1 && {
			command -v "${prefix}gcc" | sed 's/gcc$//'
			return 0
		}
	done
	return 1
}

prepare_ksu
[[ -f "$ROOT/arch/arm64/configs/$DEFCONFIG" ]] || die "missing $DEFCONFIG"

mkdir -p "$OUT"
CLANG_DIR="$(find_clang_bin || true)"
CROSS_PREFIX="$(find_cross_prefix || true)"
ARM32_PREFIX="$(find_arm32_prefix || true)"

[[ -n "$ARM32_PREFIX" ]] ||
	die "No ARM32 compiler found. Set CROSS_COMPILE_ARM32."

MAKE_ARGS=(
	ARCH=arm64
	O="$OUT"
	CROSS_COMPILE_ARM32="$ARM32_PREFIX"
)
if [[ -n "$CLANG_DIR" && -n "$CROSS_PREFIX" ]]; then
	export PATH="$CLANG_DIR:$(dirname "$CROSS_PREFIX"):$(dirname "$ARM32_PREFIX"):$PATH"
	MAKE_ARGS+=(
		LLVM=1
		LLVM_IAS=1
		CROSS_COMPILE="$CROSS_PREFIX"
		CLANG_TRIPLE=aarch64-linux-gnu-
	)
	echo "Compiler: $($CLANG_DIR/clang --version | head -1)"
elif [[ -n "$CROSS_PREFIX" ]]; then
	export PATH="$(dirname "$CROSS_PREFIX"):$(dirname "$ARM32_PREFIX"):$PATH"
	MAKE_ARGS+=(CROSS_COMPILE="$CROSS_PREFIX")
	echo "Compiler: $(${CROSS_PREFIX}gcc --version | head -1)"
else
	die "No ARM64 toolchain found. Set CROSS_COMPILE and optionally CLANG_BIN."
fi

export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-a57}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-debian}"

echo "Defconfig: $DEFCONFIG"
echo "Output:    $OUT"
make -C "$ROOT" "${MAKE_ARGS[@]}" "$DEFCONFIG"
make -C "$ROOT" "${MAKE_ARGS[@]}" olddefconfig

CONFIG="$OUT/.config"
grep -qx 'CONFIG_KSU=y' "$CONFIG" || die "CONFIG_KSU is not enabled."
grep -qx 'CONFIG_KSU_MANUAL_HOOK=y' "$CONFIG" ||
	die "CONFIG_KSU_MANUAL_HOOK is not enabled."
if grep -Eq '^(# )?CONFIG_(KSU_)?SUSFS(=|_| )' "$CONFIG"; then
	die "SUSFS options are still present in $CONFIG."
fi

{
	make -C "$ROOT" -j"$JOBS" "${MAKE_ARGS[@]}" Image.gz-dtb
} 2>&1 | tee "$LOG"

IMAGE="$OUT/arch/arm64/boot/Image.gz-dtb"
[[ -s "$IMAGE" ]] || die "build finished without Image.gz-dtb"

cp -f "$IMAGE" "$ROOT/AnyKernel3/Image.gz-dtb"
if command -v zip >/dev/null 2>&1; then
	PACKAGE="$OUT/KernelSU-Next-v3.2.0-legacy-OPPO-A57.zip"
	(
		cd "$ROOT/AnyKernel3"
		zip -qr9 "$PACKAGE" . -x '.git/*' 'README.md' '*.zip'
	)
	echo "Package: $PACKAGE"
fi

echo "Image:   $IMAGE"
echo "Log:     $LOG"
