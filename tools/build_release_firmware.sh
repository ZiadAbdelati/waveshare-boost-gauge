#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || -z "${1:-}" ]]; then
  echo "Usage: $0 <output-directory>" >&2
  exit 2
fi

output_dir="$(mkdir -p -- "$1" && cd -- "$1" && pwd -P)"
repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
build_dir="$(mktemp -d "${TMPDIR:-/tmp}/boost-gauge-release.XXXXXXXX")"
trap 'rm -rf -- "$build_dir"' EXIT

cd "$repo_dir"
idf_build=(idf.py -B "$build_dir" -D IDF_TARGET=esp32s3 -D "SDKCONFIG=$build_dir/sdkconfig")
"${idf_build[@]}" build
"${idf_build[@]}" merge-bin -o "$build_dir/boost_gauge_merged.bin"

# Match the staged file layout so esptool can use this argument file directly.
sed -e 's| bootloader/bootloader.bin$| bootloader.bin|' \
    -e 's| partition_table/partition-table.bin$| partition-table.bin|' \
    "$build_dir/flash_args" > "$build_dir/release_flash_args"

cp "$build_dir/boost_gauge.bin" \
   "$build_dir/bootloader/bootloader.bin" \
   "$build_dir/partition_table/partition-table.bin" \
   "$build_dir/ota_data_initial.bin" \
   "$build_dir/boost_gauge_merged.bin" \
   "$output_dir/"
cp "$build_dir/release_flash_args" "$output_dir/flash_args"
install -m 755 release/flash.sh "$output_dir/flash.sh"
