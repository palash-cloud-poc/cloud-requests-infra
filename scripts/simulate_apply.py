"""Dry-run apply: succeeds and records what would have been applied."""
import sys
from pathlib import Path

from check_vars import parse_tfvars


def main(paths):
    for path in paths:
        if path.endswith(".tf"):
            print(f"{path}: import accepted (simulated)")
            continue
        v = parse_tfvars(path)
        print(f"Applied {v.get('name')} ({v.get('size')}) in {v.get('location')} (simulated).")
    print("Simulated apply (TERRAFORM_REAL=false).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
