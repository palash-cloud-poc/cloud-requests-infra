"""Dry-run plan: shows what would be created without talking to Azure."""
import sys
from pathlib import Path

from check_vars import parse_tfvars


def main(paths):
    for path in paths:
        if path.endswith(".tf"):
            print(f"{path}: import block for an existing resource")
            continue
        v = parse_tfvars(path)
        print(f"{path}: Plan: 1 to add, 0 to change, 0 to destroy.")
        print(f"  + {v.get('name')} ({v.get('size')}) in {v.get('location')}, "
              f"public_ip={v.get('public_ip')}")
    print("Simulated plan (TERRAFORM_REAL=false).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
