#!/usr/bin/env python3
"""Exercise the actual BLE OTA receiver with fake NimBLE, FreeRTOS and flash."""
import os
from pathlib import Path
import subprocess
import tempfile


def main():
    source = Path(__file__).resolve().parents[2] / "main/boost_ble_ota.c"
    # Compile the entire receiver except for platform headers and the build guard.
    body = source.read_text(encoding="utf-8")
    body = body[body.index('enum { BEGIN'):body.rindex('#endif')]
    fixture = Path(__file__).with_suffix(".c").read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory() as directory:
        exe = Path(directory) / "test_ble_ota"
        subprocess.run([os.environ.get("CC", "cc"), "-std=c11", "-x", "c", "-",
                        "-lz", "-o", str(exe)], input=fixture.replace('#include "boost_ble_ota.c"', body),
                       text=True, check=True)
        subprocess.run([str(exe)], check=True, timeout=10)


if __name__ == "__main__":
    main()
