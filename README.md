# Infrastructure repository template

Copy the contents of this folder into an empty GitHub repository (or use it as the
starting point for a new one). The Cloud Request Agent writes only under `requests/`
and only on branches named `req/<ticket-id>-<run-id>`; everything else here is the
guardrail around those changes.

## What is in here

```
.github/workflows/terraform.yml   validate, plan, policy, apply
CODEOWNERS                        replace the placeholder team
policy/check_policy.py            the five policy rules
scripts/check_vars.py             dry-run validate
scripts/simulate_plan.py          dry-run plan
scripts/simulate_apply.py         dry-run apply
terraform/                        root module and linux_vm / windows_vm / storage_account
requests/.gitkeep                the only folder the agent may write to
```

## Repository settings

Protect the base branch (`main` by default) with a ruleset or branch protection:

- require a pull request before merging;
- require at least one approving review;
- require the status checks **exactly** named `validate`, `plan` and `policy`;
- dismiss stale reviews when new commits are pushed;
- block direct pushes, including for administrators;
- keep the bypass list empty.

Replace `@your-org/platform-engineers` in `CODEOWNERS` with the real platform team.
The workflow file, `policy/` and `requests/` should all require that team's review.
The agent token must not be able to change these settings or edit `.github/`,
`CODEOWNERS`, `policy/` or the Terraform modules.

## Placeholders to replace

| Placeholder | Where | Replace with |
|---|---|---|
| `@your-org/platform-engineers` | `CODEOWNERS` | your platform engineering team |
| `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | repository variables | the OIDC app registration and subscription |
| `TF_STATE_RESOURCE_GROUP`, `TF_STATE_STORAGE_ACCOUNT`, `TF_STATE_CONTAINER` | repository variables | your Terraform state backend |
| `dev` environment | workflow `apply` job | the GitHub Environment allowed to deploy |
| module bodies | `terraform/modules/*/main.tf` | real resources, if you want real applies |

## `TERRAFORM_REAL`

The workflow has two modes, selected by the repository variable `TERRAFORM_REAL`:

- `false` (default) — no cloud access:
  - `validate` parses the request file and checks required variables;
  - `plan` prints a simulated plan;
  - `policy` runs the five rules against the tfvars (or a real plan JSON when present);
  - `apply` succeeds with a simulated apply.
- `true` — real Terraform against the dev subscription:
  - `validate` runs `terraform fmt -check`, `terraform init -backend=false` and
    `terraform validate`;
  - `plan` logs in with Azure OIDC, initialises the state backend and runs
    `terraform plan` with the request file as `-var-file`;
  - `policy` reads the plan JSON;
  - `apply` (only on a push to `main`) logs in with OIDC and runs `terraform apply`.

No cloud secrets are stored in GitHub. The apply job uses the `dev` GitHub
Environment and the OIDC federated credential. The real path is a skeleton: it
assumes the state backend, resource groups and module bodies exist. It is not
configured by the POC, and the default is the dry run.

### Import PRs

For an existing resource the agent opens a second PR containing an `import` block
(`requests/<ticket>-import-<n>.tf`). The dry-run workflow treats it as a simulated
import. With `TERRAFORM_REAL=true` the block must be applied from the Terraform root
module (Terraform imports config, not variable files), so wire that step to your own
module layout before enabling the flag.

## Request file

The harness writes a normal Terraform variable file:

```hcl
item = "linux_vm"
name = "vm-appx-dev-01"
resource_group = "rg-appx-dev"
location = "southeastasia"
size = "Standard_B2s"
public_ip = false
tags = {
  owner = "priya.n"
  app = "APP-X"
  env = "dev"
  cost_centre = "CC-3105"
  ticket = "REQ-1001"
}
```

`policy/check_policy.py` enforces the same five rules as the local harness: required
tags, allowed regions, no public IP, no destroy or replace, and the naming convention.

## Verify after setup

From the agent folder, run:

```powershell
python setup_github.py
```

It checks the token and repository access, the base branch, branch
protection/rulesets (pull requests, the three named checks, at least one review,
direct pushes blocked), CODEOWNERS, the workflow file, reviewer write access, that
the approver token is a different user, and that Actions is enabled. It never prints
tokens.

## Live path (real Terraform, local Azure emulator)

Request files under `requests/live/` create one real storage account, with a private `logs`
container, with Terraform against Floci AZ, a local Azure emulator. No Azure account and no cost.

- `terraform-live.yml`: on the PR, validate, plan (preview) and policy run on GitHub-hosted runners.
  After a reviewed merge, `live-plan` runs a real `terraform plan` on the self-hosted runner (label
  `floci`) and checks the plan JSON with `check_policy.py --live`: exactly one storage account and
  one private container are created and nothing else, Standard_LRS, resource group `rg-cloudreq-live`. `apply` then waits for a platform
  engineer to approve the `azure-live` environment and applies exactly that saved plan.
- `live-teardown.yml`: started by hand after a demo; destroys every live resource (same approval).
- `live/main.tf`: the only emulator-specific part is the provider block. For real Azure, replace it
  with an OIDC login; modules, workflow and policy stay the same.
- The runner script `scripts/live.ps1` runs Terraform in the `hashicorp/terraform:1.9.8` container on
  the emulator's docker network and keeps state in `D:\floci-state` on the runner.
