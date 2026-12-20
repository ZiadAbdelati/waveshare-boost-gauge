"""Run the production HTTP/BLE writer against a simulated panel and OTA slots."""
import os
from pathlib import Path
import subprocess
import tempfile


def main():
    source = Path(__file__).resolve().parents[2] / "main/boost_ota.c"
    body = source.read_text(encoding="utf-8")
    body = body[body.index("static atomic_flag"):]
    fixture = Path(__file__).with_suffix(".c").read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory() as directory:
        exe = Path(directory) / "test_ota_writer"
        subprocess.run([os.environ.get("CC", "cc"), "-std=c11", "-x", "c", "-",
                        "-o", str(exe)], input=fixture.replace('#include "boost_ota.c"', body),
                       text=True, check=True)
        subprocess.run([str(exe)], check=True, timeout=10)


if __name__ == "__main__":
    main()
