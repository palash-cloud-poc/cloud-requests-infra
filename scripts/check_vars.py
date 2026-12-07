"""Dry-run validate: parse the request tfvars and check required variables.

Used when TERRAFORM_REAL=false so the validate job still has real work to do
without cloud credentials or a Terraform install.
"""
import json
import re
import sys
from pathlib import Path

REQUIRED = ("name", "resource_group", "location", "size", "public_ip", "tags")


def _literal(value):
    value = value.strip().rstrip(",")
    try:
        return json.loads(value)
    except ValueError:
        return value.strip('"')


def parse_tfvars(path):
    """Parse the flat tfvars format the harness writes, including the tags block."""
    text = Path(path).read_text(encoding="utf-8")
    values = {}
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        line = lines[i].strip()
        match = re.match(r"^([A-Za-z_][\w]*)\s*=\s*(.+)$", line)
        if not match or line.startswith("#"):
            i += 1
            continue
        key, value = match.group(1), match.group(2).strip()
        if value == "{":
            block = {}
            i += 1
            while i < len(lines) and lines[i].strip() != "}":
                inner = re.match(r"^([A-Za-z_][\w]*)\s*=\s*(.+)$", lines[i].strip())
                if inner:
                    block[inner.group(1)] = _literal(inner.group(2))
                i += 1
            values[key] = block
        else:
            values[key] = _literal(value)
        i += 1
    return values


def main(paths):
    errors = []
    for path in paths:
        if path.endswith(".tf"):
            continue  # import block: the plan exports the address that matters
        v = parse_tfvars(path)
        for key in REQUIRED:
            if key not in v:
                errors.append(f"{path}: missing required variable {key}")
        if not isinstance(v.get("public_ip"), bool):
            errors.append(f"{path}: public_ip must be a bool")
        if not isinstance(v.get("tags"), dict):
            errors.append(f"{path}: tags must be a map")
    if errors:
        print("\n".join(errors))
        return 1
    print(f"Validated {len(paths)} request file(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
