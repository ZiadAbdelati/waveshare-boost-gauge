"""Run the gauge's source identification and Device info read code on a fake slot."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def main():
    ble = (ROOT / "main/boost_app_ble.c").read_text()
    ota = (ROOT / "main/boost_ble_ota.c").read_text()
    source = ota[ota.index("static const esp_partition_t *s_base;"):ota.index("enum { BEGIN")]
    snapshot = ble[ble.index("static char s_device_info["):ble.index("/* Per-connection log CSV")]
    access = ble[ble.index("static int app_dev_info_access("):ble.index("#define APP_LOG_MAGIC")]
    code = Path(__file__).with_suffix(".c").read_text()
    code = code.replace("// PRODUCTION", source + snapshot + access)
    with tempfile.TemporaryDirectory() as directory:
        exe = Path(directory) / "source"
        subprocess.run([os.environ.get("CC", "cc"), "-std=c11", "-x", "c", "-", "-o", str(exe)],
                       input=code, check=True, text=True)
        info = json.loads(subprocess.check_output([str(exe)]))
        assert info["fw"] == "a" * 31 and info["ip"] == "192.168.100.101"
        assert info["ota"] == 2 and info["delta"] == 1
        assert info["sha256"] == bytes(range(224, 256)).hex()
    print("PASS source digest coverage, slot bounds and fragmented Device info")


if __name__ == "__main__":
    main()
