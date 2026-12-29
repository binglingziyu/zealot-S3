"""Verify a locally built IPA on a macOS build machine before upload."""
import argparse
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import zipfile


def verify(path):
    if sys.platform != "darwin":
        raise ValueError("Run this optional build step on macOS with codesign.")
    with zipfile.ZipFile(path) as archive, tempfile.TemporaryDirectory() as temp:
        for entry in archive.infolist():
            parts = entry.filename.rstrip("/").split("/")
            if any(part.startswith("._") or part in (".DS_Store", "__MACOSX") for part in parts):
                raise ValueError("Remove macOS metadata: " + entry.filename)
            if parts[0] != "Payload":
                continue
            if any(part in ("", ".", "..") for part in parts) or stat.S_ISLNK(entry.external_attr >> 16):
                raise ValueError("Invalid IPA path: " + entry.filename)
            if not entry.is_dir() and Path(temp, *parts).exists():
                raise ValueError("Duplicate IPA path: " + entry.filename)
            archive.extract(entry, temp)
        apps = list(Path(temp, "Payload").glob("*.app"))
        if len(apps) != 1:
            raise ValueError("Expected one Payload/*.app")
        subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "--deep",
                        "--all-architectures", "-R=anchor apple generic", str(apps[0])], check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    try:
        verify(parser.parse_args().ipa)
    except (OSError, ValueError, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
    print("IPA codesign verification passed")
