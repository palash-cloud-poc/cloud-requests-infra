"""Five policy rules, enforced on a Terraform plan JSON or a request tfvars file.

Rules (same thresholds as the local harness in agent.py):
  1. required tags present (owner, app, env, cost_centre, ticket)
  2. region allowed (southeastasia, malaysiawest)
  3. no public IP
  4. no destroy or replace actions
  5. resource name follows the naming convention for its type

With --live (requests/live/*), more rules. On a real plan: exactly one storage account and one
private container are created and nothing else changes. On tfvars and plan: Standard_LRS only,
landing-zone resource group only.

Exit code 0 only when every rule passes.
"""
import argparse
import json
import re
import sys
from pathlib import Path

ALLOWED_REGIONS = {"southeastasia", "malaysiawest"}
REQUIRED_TAGS = ("owner", "app", "env", "cost_centre", "ticket")
NAME_PATTERNS = {
    "azurerm_linux_virtual_machine": r"^vm-[a-z0-9]+-(dev|test|uat|prod)-[0-9]{2}$",
    "azurerm_windows_virtual_machine": r"^vm-[a-z0-9]+-(dev|test|uat|prod)-[0-9]{2}$",
    "azurerm_storage_account": r"^st[a-z0-9]{3,22}$",
}
DESTRUCTIVE = {"delete", "replace"}
LIVE_TYPE, LIVE_SKU, LIVE_RG = "azurerm_storage_account", "LRS", "rg-cloudreq-live"
LIVE_CHILD = "azurerm_storage_container"  # the private "logs" container that live/main.tf adds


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


def from_tfvars(path):
    if path.endswith(".tf"):
        return []  # import block: the imported resource already exists; nothing new to police
    v = parse_tfvars(path)
    kind = v.get("item", "linux_vm")
    rtype = "azurerm_storage_account" if kind == "storage_account" else f"azurerm_{kind}"
    return [{"type": rtype, "name": v.get("name", ""), "location": v.get("location", ""),
             "public_ip": v.get("public_ip"), "tags": v.get("tags") or {}, "actions": ["create"],
             "sku": str(v.get("size", "")).replace("Standard_", ""), "resource_group": v.get("resource_group")}]


def from_plan(path):
    doc = json.loads(Path(path).read_text(encoding="utf-8"))
    out = []
    for rc in doc.get("resource_changes") or []:
        change = rc.get("change") or {}
        after = change.get("after") or {}
        out.append({"type": rc.get("type") or rc.get("address", "").split(".")[0],
                    "name": after.get("name") or rc.get("address", ""),
                    "location": after.get("location", ""),
                    "public_ip": after.get("public_ip_address") or after.get("public_ip"),
                    "tags": after.get("tags") or {},
                    "actions": change.get("actions") or [],
                    "sku": after.get("account_replication_type"),
                    "access": after.get("container_access_type"),
                    "resource_group": after.get("resource_group_name")})
    return out


def evaluate(resources):
    checks = []
    top = [r for r in resources if r["type"] != LIVE_CHILD]  # a container has no tags or region of its own
    checks.append(("Required tags present", all(all(r["tags"].get(t) for t in REQUIRED_TAGS) for r in top)))
    checks.append(("Region allowed", all(r["location"] in ALLOWED_REGIONS for r in top)))
    checks.append(("No public IP", all(not r["public_ip"] for r in resources)))
    checks.append(("No destroy or replace", all(not (set(r["actions"]) & DESTRUCTIVE) for r in resources)))
    named = []
    for r in resources:
        pattern = NAME_PATTERNS.get(r["type"])
        named.append(True if not pattern else bool(re.fullmatch(pattern, r["name"])))
    checks.append(("Name follows convention", all(named)))
    return checks


def evaluate_live(resources, plan=False):
    changed = [r for r in resources if r["actions"] not in (["no-op"], ["read"])]
    accounts = [r for r in changed if r["type"] == LIVE_TYPE]
    checks = []
    if plan:  # tfvars only describe the account; the container comes from live/main.tf
        checks += [
            ("Live: creates exactly one storage account and one container, nothing else",
             all(r["actions"] == ["create"] for r in changed)
             and sorted(r["type"] for r in changed) == sorted([LIVE_TYPE, LIVE_CHILD])),
            ("Live: container is private", all(r["access"] == "private" for r in changed if r["type"] == LIVE_CHILD)),
        ]
    else:
        checks.append(("Live: storage account only", len(accounts) == 1 and len(changed) == 1))
    checks += [
        ("Live: Standard_LRS only", all(r["sku"] == LIVE_SKU for r in accounts)),
        ("Live: landing-zone resource group only", all(r["resource_group"] == LIVE_RG for r in accounts)),
    ]
    return checks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--plan")
    ap.add_argument("--tfvars")
    ap.add_argument("--live", action="store_true", help="also apply the live-path rules")
    args = ap.parse_args()
    if not args.plan and not args.tfvars:
        ap.error("one of --plan or --tfvars is required")
    resources = from_plan(args.plan) if args.plan else from_tfvars(args.tfvars)
    checks = evaluate(resources) + (evaluate_live(resources, plan=bool(args.plan)) if args.live else [])
    for rule, ok in checks:
        print(f"{'PASS' if ok else 'FAIL'}  {rule}")
    return 0 if all(ok for _, ok in checks) else 1


if __name__ == "__main__":
    sys.exit(main())
