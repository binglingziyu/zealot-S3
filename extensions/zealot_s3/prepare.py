"""Materialize a committed snapshot outside the source tree for local Rails/Vite."""
from argparse import ArgumentParser
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, help="New directory outside the checkout")
    parser.add_argument("--ref", default="HEAD", help="Commit or tree to export")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    target = args.destination.resolve()
    if target.is_relative_to(root):
        parser.error("Choose a destination outside the checkout")
    ref = subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", args.ref + "^{tree}"],
        cwd=root, text=True
    ).strip()
    target.mkdir()
    with tempfile.TemporaryFile() as archive:
        subprocess.run(["git", "archive", ref], cwd=root, stdout=archive, check=True)
        archive.seek(0)
        subprocess.run(["tar", "-xf", "-"], cwd=target, stdin=archive, check=True)
    subprocess.run(["sh", "extensions/zealot_s3/compat/apply.sh"], cwd=target, check=True)
    print(f"Ready: {target} ({ref})")


if __name__ == "__main__":
    main()
