#!/usr/bin/env python3
"""Exercise the iOS BLE queue and simulated gauge on an isolated simulator."""
import json
from pathlib import Path
import subprocess
import tempfile

PROJECT = Path(__file__).resolve().parents[2] / "apps/ios/BoostGauge"


def simctl(*args):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True).strip()


def main():
    runtimes = json.loads(simctl("list", "runtimes", "-j"))["runtimes"]
    supported = [r for r in runtimes if r["isAvailable"] and r["name"].startswith("iOS ")
                 and int(r["version"].split(".")[0]) >= 17]
    if not supported:
        raise SystemExit("Install an iOS 17+ simulator runtime in Xcode to run the BLE suite.")
    runtime = max(supported, key=lambda r: tuple(map(int, r["version"].split("."))))
    iphone = next(d for d in runtime["supportedDeviceTypes"] if d["name"].startswith("iPhone"))
    device = simctl("create", "BoostGauge BLE tests", iphone["identifier"], runtime["identifier"])
    try:
        with tempfile.TemporaryDirectory(prefix="boost-ios-") as derived:
            result = subprocess.run([
                "xcodebuild", "test", "-project", "BoostGauge.xcodeproj",
                "-scheme", "BoostGauge", "-destination", f"platform=iOS Simulator,id={device}",
                "-derivedDataPath", derived, "-parallel-testing-enabled", "NO",
                "-only-testing:BoostGaugeTests", "CODE_SIGNING_ALLOWED=NO"
            ], cwd=PROJECT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                text=True, timeout=600)
            lines = result.stdout.splitlines()
            if result.returncode:
                for line in lines:
                    if ": error:" in line or "failed (" in line:
                        print(line)
                raise SystemExit("\n".join(lines[-20:]) or "xcodebuild test failed")
            for line in lines:
                if "Executed " in line or "TEST SUCCEEDED" in line:
                    print(line.strip())
    finally:
        simctl("delete", device)


if __name__ == "__main__":
    main()
