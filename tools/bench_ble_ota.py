"""Compare v1 and v2 BLE OTA packet counts offline, without accessing a gauge.

This models raw DEFLATE with host zlib. Encoder output varies by platform.
It excludes setup, END, ATT/link headers, retransmission and radio timing.
"""
import argparse
from pathlib import Path
import zlib

WINDOW = 8192
HEADER = 5  # DATA opcode and offset


def encode(block):
    encoder = zlib.compressobj(level=6, wbits=-15)
    compressed = encoder.compress(block) + encoder.flush()
    if len(compressed) >= len(block):
        return block
    if zlib.decompress(compressed, -15) != block:
        raise ValueError("Block failed round trip")
    return compressed


def costs(blocks, write_size):
    capacity = write_size - HEADER
    writes = sum((len(block) + capacity - 1) // capacity for block in blocks)
    payload = sum(map(len, blocks))
    return payload, writes, payload + HEADER * writes + 5 * len(blocks)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path, nargs="?", default=Path("release/boost_gauge.bin"))
    args = parser.parse_args()
    image = args.image.read_bytes()
    if not image:
        parser.error("Empty firmware")
    raw = [image[i:i + WINDOW] for i in range(0, len(image), WINDOW)]
    fast = [encode(block) for block in raw]
    print(f"{len(raw)} windows, {sum(a is b for a, b in zip(raw, fast))} raw fallbacks")
    print("write_max  version  payload  DATA_writes  GATT_bytes  saved")
    for limit in (137, 182, 244):
        baseline = costs(raw, limit)[2]
        for version, blocks in enumerate((raw, fast), 1):
            payload, writes, total = costs(blocks, limit)
            print(f"{limit:9} {version:8} {payload:8} {writes:12}"
                  f" {total:11} {1 - total / baseline:6.1%}")


if __name__ == "__main__":
    main()
