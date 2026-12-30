#!/usr/bin/env bash
set -euo pipefail

if [[ $(uname -s) != Darwin ]]; then
  printf 'This build requires macOS (Xcode, aea, hdiutil, diskutil).\n' >&2
  exit 1
fi

workspace=${1:?Usage: bash build-macos.sh BUILD_WORKSPACE}
ram_sku=${SHENG_RAM_SKU:-12gb}

if [[ ! ${UNIXNU_UNIQUE_CHIP_ID:-} =~ ^[0-9a-fA-F]{8}$ ]]; then
  printf 'UNIXNU_UNIQUE_CHIP_ID must be 8 hex digits for UniXNU-sheng v1.1.2\n' >&2
  exit 1
fi
if [[ -z ${UNIXNU_LAB_PASSWORD:-} ]]; then
  printf 'UNIXNU_LAB_PASSWORD must be set\n' >&2
  exit 1
fi

workspace=$(cd "$workspace" && pwd)
cd "$workspace/UniXNU-sheng"

export UNIXNU_UNIQUE_CHIP_ID
export UNIXNU_LAB_PASSWORD

# Build stock UniXNU-sheng v1.1.2 macOS 27.3 (16K/4K hybrid, NativeMetal) for userdata
scripts/package.sh \
  --os macos \
  --page-size 16k \
  --ram "$ram_sku" \
  --gpu-backend native \
  --unixnu "$workspace/UniXNU" \
  --uefi "$workspace/uefi-sheng" \
  --init-data

target="$workspace/UniXNU/out/sheng/macos-27.3-26C5035r/sheng_macos"
boot_img="$target/boot/boot-${ram_sku}.img"
if [[ ! -f "$boot_img" ]]; then
  boot_img="$target/boot/boot.img"
fi

python3 - "$boot_img" <<'PY'
import sys
from pathlib import Path

boot_img = Path(sys.argv[1])
size = boot_img.stat().st_size
if not (0 < size <= 201326592):
    raise SystemExit(f'Boot image size {size} exceeds 192 MiB (201326592 bytes)')
print(f'Verified boot_img={boot_img.name} ({size} bytes)')
PY

# Build userdata-root.img + userdata-root.json with verified-root hash objects (stock userdata target)
cd "$workspace/UniXNU"
objects=()
for window in OS SystemOS App; do
  hashes="$target/tree/build/verified-root-$window/hashes.bin"
  if [[ -f "$hashes" ]]; then
    objects+=(--object "$window.vroot=$hashes")
  fi
done
./unixnu build userdata -D "$workspace/UniXNU-sheng" --os macos-27 "${objects[@]}"

printf 'Boot image: %s\n' "$boot_img"
printf 'Root image: %s/userdata/userdata-root.img\n' "$target"
