# codazo-foundations infra code

Terraform for the Codazo Tech AWS Organization: the accounts, Control Tower
landing zone, guardrails, Identity Center access, billing alerts and a few
member-account resources.

Why it is built this way, what it was based on and
what is still open are in [docs/decisions.md](docs/decisions.md).

The detailed build plan, phase by phase with what was found and changed along the way, is in
the private `codazo-notes` repo (`aws-organization-plan.md`).

> **A reference, not a module.** This is the live setup of one small company,
> shared to show how it's done. It won't apply to your organization as is:
> names, regions, accounts and guardrails are mine, and some resources were
> imported rather than created. Read it, take what fits, and plan before you
> apply anything. MIT licensed ([LICENSE](LICENSE)), with no warranty.

## Day to day

```sh
awslogin                             # once per session
awslogin-agent                       # sign in the Claude Code agent (approve in Firefox, as agent)

cd org                               # direnv picks the profiles for the folder
tfp                                  # plan, read-only
tfa                                  # apply, as admin (prints "running as ...")
tfadmin state rm ...                 # any other state-changing command, as admin

pre-commit run --all-files           # all checks, without committing (they also run on git commit)
tfi -upgrade                         # after bumping a provider
```

More:

- how the profiles and helpers work: [Profiles and helpers](#profiles-and-helpers);
- a new account, and a Terraform folder for it: [Adding a member account](#adding-a-member-account).

## Design

- **Control Tower sets up the landing zone; Terraform manages everything.**
  Anything made in the console was imported, so the code describes what is live.
- **One account per purpose, grouped into OUs.** Management runs no workloads.
  Prod, UAT, sandbox and personal are kept apart, so guardrails and budgets
  apply per OU and per account.
- **People sign in through Identity Center only.** Read-only is the default;
  admin is a separate profile that you pick on purpose. Nobody has long-lived
  access keys: member accounts can't create IAM users or keys (an SCP), and in
  management the only IAM user is break-glass, which has no keys.
- **Two regions.** eu-central-1 is home and us-east-1 is for global services.
  Every other region is denied.
- **Guardrails come before workloads.** SCPs, RCPs and Config controls are on
  every OU, sign-ins by root or break-glass send an alert, and budgets catch
  surprises early.
- **Small roots, split by their expected rate of change,** each with its own state, so
  a plan stays quick and a mistake stays contained.

## Layout

Each folder is its own Terraform root with its own state, split by expected
rate of change. All state is in the `codazo-foundations-tfstate` bucket (management,
eu-central-1), under `<folder>/terraform.tfstate`.

| Folder | What it manages | Account |
|---|---|---|
| `bootstrap/` | The state bucket and its policy | management |
| `landing-zone/` | The Control Tower landing zone (version, governed regions, logging, Config) | management |
| `org/` | The organization and its guardrails (see below) | management |
| `identity/` | Identity Center access, break-glass, sign-in alerts | management |
| `billing/` | Budgets (org and per account) and Cost Anomaly Detection (us-east-1) | management |
| `accounts/sandbox/` | Resources in codazo-sandbox (the chess games bucket) | codazo-sandbox |
| `accounts/personal/` | Resources in tamas-szabo-personal (the personal files bucket) | tamas-szabo-personal |
| `modules/` | `private-bucket`, `sso-group`, `signin-alert` | — |
| `scripts/` | `tfvars-backup.sh`, `check-no-ids.sh` (pre-commit hook) | — |

`org/` holds most of the structure, one file per concern:

| File | What it manages |
|---|---|
| `organization.tf` | The organization (all features, enabled policy types, trusted services) and the OUs: Security, Workloads, Sandbox, Personal |
| `accounts.tf` | Every account, with its OU |
| `baselines.tf` | OU registration with Control Tower (`AWSControlTowerBaseline` per OU) |
| `controls.tf` | Control Tower controls on every OU, with the ones skipped and why |
| `scps.tf` | Our own SCPs (`DenyLeaveAndCloseAccount` on the root, `DenyIAMUsersAndAccessKeys` on Workloads, Personal and Sandbox) |
| `root_access.tf` | Centralized root access: no root credentials in member accounts |

Every provider sets `allowed_account_ids`, so a folder refuses to run against
the wrong account. Every provider also sets `default_tags` (`ManagedBy`, `Repo`,
and `Folder`, the root that owns it), so a resource found in the console
points back to its code and state. Irreplaceable resources have `prevent_destroy`.

## Accounts

| OU | Account | Purpose |
|---|---|---|
| (root) | codazo-management | Organization, Control Tower, Identity Center, billing. Runs no workloads. SCPs never apply here. |
| Security | log-archive | Control Tower's CloudTrail and Config logs |
| Security | audit | Control Tower's security tooling and Config aggregation |
| Workloads | codazo-prod | Production (the tamas-szabo.com site, planned) |
| Workloads | codazo-uat | Staging |
| Sandbox | codazo-sandbox | Playground; keeps its default VPCs |
| Personal | tamas-szabo-personal | Personal files |

Governed regions: **eu-central-1** (home) and **us-east-1**. Region deny blocks
every other region in member accounts.

## Profiles and helpers

Access is through Identity Center (`codazo` sso-session in `~/.aws/config`).
Each account has a `<name>-readonly` profile and, except log-archive and audit,
a `<name>-admin` one, by short name: `mgmt`, `log-archive`, `audit`, `prod`,
`uat`, `sandbox`, `personal`.

direnv picks the profile per folder:

- the root `.envrc` sets `AWS_PROFILE=mgmt-readonly` and `TF_APPLY_PROFILE=mgmt-admin`;
- `accounts/<name>/.envrc` runs `source_up` and sets `<name>-readonly` / `<name>-admin`.

So plain `terraform` (and `tfp`) always runs read-only. Plans still lock
normally: the ReadOnly permission set may write `*.tflock` objects in the
state bucket, and nothing else. Only `tfadmin`/`tfa` switch to the admin role,
and an apply is always done by a person after reading the plan.

The helpers live in `~/.zshrc`: `awslogin` is
`aws sso login --sso-session codazo`; `tf`, `tfp`, `tfi`, `tfv`, `tff` are aliases
for `terraform`, `plan`, `init`, `validate` and `fmt -recursive`. The admin
ones, in a sketch:

```sh
tfadmin() { AWS_PROFILE="${TF_APPLY_PROFILE:-$AWS_PROFILE}" terraform "$@"; }
tfa() { tfadmin apply "$@"; }
```

Outside a direnv folder `TF_APPLY_PROFILE` is unset, so `tfa` falls back to the
current profile; nothing else in other repos changes.

## State

One bucket, one key per folder, S3-native locking (`use_lockfile = true`, no
DynamoDB). Versioning keeps old state versions (see `bootstrap/`).

Management folders reach the bucket through IAM. The `accounts/*` folders run
with member-account credentials, so the bucket policy (`local.member_state` in
`bootstrap/main.tf`) gives each member account's SSO roles only its own key:
ReadOnlyAccess may read state and take the lock, AdministratorAccess may also
write state. No other key in the bucket is visible to them.

## How it was built, and what depends on what

The folders were built once, in this order. It is also the dependency order:
when a change spans several folders, apply them top to bottom (a new account,
for example: `org/`, then `bootstrap/`, then its `accounts/<name>/` folder).

1. `bootstrap/`: the state bucket. Its first apply ran with local state, since
   the bucket didn't exist yet; `terraform init -migrate-state` then moved its
   state into the bucket.
2. `landing-zone/`: launched in the console, which also created the log-archive
   and audit accounts, then imported.
3. `org/`: organization, OUs, accounts, OU registration (baselines), controls,
   SCPs, centralized root access.
4. `identity/`: needs Identity Center, which the landing zone enabled.
5. `billing/`: needs the accounts from `org/`.
6. `accounts/*`: need their account from `org/` and their `local.member_state`
   entry in `bootstrap/`.

Everything that existed before Terraform was imported (import blocks plus
`terraform plan -generate-config-out`); the import blocks were removed once
applied.

## Adding a member account

In dependency order. Account names below are like `codazo-<name>`; `<name>` is
the short name used for folders and profiles.

1. **Create it in `org/`.** Add an `aws_organizations_account` to
   `org/accounts.tf`, copying `sandbox`: name, `email = var.account_emails["<name>"]`,
   its OU as `parent_id`, `role_name = "AWSControlTowerExecution"`,
   `prevent_destroy` and `ignore_changes = [role_name]`. Add the root email
   (a new Gmail plus address) to `account_emails` in `org/terraform.tfvars`,
   then apply `org/`.
2. **Check it is enrolled** in Control Tower (console > Organization: state
   *Enrolled*). The OU's baseline and controls then cover it. If it isn't,
   re-register its OU. Enrollment also creates an Identity Center "Admin User"
   for the account email with a direct admin assignment: delete both, and
   don't accept the invitation.
3. **Apply `identity/`.** No code change: every active account gets the
   ReadOnly and Admins assignments. If the account will hold non-public data,
   add it to `local.data_accounts` first. That only blocks S3 downloads: if the
   data is anywhere else, widen the deny first (see the comment there).
4. **Add its budget** to `local.account_budgets` in `billing/budgets.tf` and
   apply `billing/`.
5. **Add CLI profiles:** `<name>-readonly` and `<name>-admin` in `~/.aws/config`,
   and `<name>-readonly` in `~/.aws/config-agent`.
6. **Refresh the tfvars note** in Bitwarden (`scripts/tfvars-backup.sh --copy`).

### Its Terraform folder

Only if Terraform will manage resources inside the account:

1. **Let it reach its state:** add `"accounts/<name>" = "codazo-<name>"` to
   `local.member_state` in `bootstrap/main.tf` and apply `bootstrap/`. It
   belongs there because `bootstrap/` owns the state bucket's policy; it looks
   up the account's ID by name, so the account must exist first (step 1 above).
2. **Create `accounts/<name>/`** with the same backend block as the others (key
   `accounts/<name>/terraform.tfstate`, `workspace_key_prefix =
   "accounts/<name>/env:"`, no `profile`) and
   `allowed_account_ids = [var.account_id]` on the provider. The ID goes in a
   new `terraform.tfvars` (with a committed `.example`); refresh the Bitwarden
   note again.
3. **Add `accounts/<name>/.envrc`,** so direnv switches to that account's
   profiles instead of the management ones from the root `.envrc`, then run
   `direnv allow`:

   ```sh
   source_up
   export AWS_PROFILE=<name>-readonly
   export TF_APPLY_PROFILE=<name>-admin
   ```

## tfvars

**No account IDs or email addresses are committed**, in code, comments or docs.
The real values are in gitignored `terraform.tfvars` files, one per folder.
Each has a committed `terraform.tfvars.example` showing the variables.

**Backup:** all of them are in one Bitwarden Secure Note,
`codazo-foundations terraform.tfvars`, each under a `# ==== <path> ====` header.

```sh
scripts/tfvars-backup.sh --copy                       # refresh: copy all, paste over the note
pbpaste | scripts/tfvars-backup.sh --check            # is the note up to date? (writes nothing)
pbpaste | scripts/tfvars-backup.sh --restore          # write missing files, report any that differ
pbpaste | scripts/tfvars-backup.sh --restore --force  # also overwrite files that differ
```

**After changing any `terraform.tfvars`, run `tff`, then refresh the note.**
`--check` says whether it is up to date.
Without the note, rebuild each file from its `.example`; the account IDs are in
the Organizations console.

## Pre-commit hooks

Every `git commit` runs the checks in `.pre-commit-config.yaml` on the staged
files and stops the commit if one fails:

| Hook | Checks |
|---|---|
| pre-commit-hooks | merge conflict markers, YAML, large files, private keys, trailing whitespace and final newlines (fixed in place) |
| `terraform_fmt` | formatting (fixed in place) |
| `terraform_validate` | each changed folder and module validates, one at a time (runs `init -backend=false` only if needed) |
| `terraform_trivy` | security misconfigurations, HIGH and CRITICAL only |
| `gitleaks` | secrets: keys, tokens, passwords |
| `no-account-ids-or-emails` | 12-digit numbers and email addresses (`scripts/check-no-ids.sh`); placeholder IDs like `111111111111` and `example.com` addresses are allowed |

**Setup on a new machine:**

```sh
brew install pre-commit trivy gitleaks
pre-commit install            # hooks run on every commit from now on
pre-commit run --all-files    # the first run downloads the hooks
```

- A hook that fixed files in place (fmt, whitespace) fails the commit: review
  the changes, `git add` them and commit again.
- An accepted trivy finding goes in `.trivyignore`, with a comment saying why.
- Updating: `pre-commit autoupdate` bumps the hook versions; commit the result.
- No tflint: Homebrew has no formula for it, and its rules add little here
  (no EC2). `validate` and trivy cover correctness and security.
- `git commit --no-verify` skips the hooks. Don't, unless a hook itself is broken.

## Guardrails

- **Region deny** (`AWS-GR_REGION_DENY`, from the landing zone) on every OU:
  only eu-central-1 and us-east-1. Control Tower's own role is exempt.
- **Control Tower controls** (`org/controls.tf`), on every OU:
  - preventive: no root access keys, no public EBS snapshots or AMIs, S3 only
    over HTTPS and only for principals inside the org (plus AWS services);
  - detective (Config rules): public S3 buckets, SSH and other common ports
    (FTP, RDP, MySQL) open to the world, unencrypted EBS volumes.
  The file lists the controls skipped and why. To add one, look up its catalog
  ID with the command in the file header and add it to `local.controls`.
  Proactive controls are CloudFormation hooks and don't apply to Terraform.
- **Our SCPs** (`org/scps.tf`): `DenyLeaveAndCloseAccount` on the root, and
  `DenyIAMUsersAndAccessKeys` on Workloads, Personal and Sandbox: no IAM users,
  console passwords or access keys there, except by Control Tower's own roles.
- **Centralized root access** (`org/root_access.tf`): member accounts have no
  root credentials. Root-only tasks in a member account use a short root
  session from management (IAM console > Root access management).
- **No S3 downloads in data accounts:** the ReadOnly permission set can't
  download S3 objects in `local.data_accounts` (`identity/identity_center.tf`),
  currently tamas-szabo-personal. Only S3 is covered: ReadOnlyAccess still reads
  DynamoDB items, log events, SSM parameters and Lambda code. **When prod starts
  storing anything that isn't public (customer data, backups, exports), add
  `codazo-prod` there, and widen the deny to wherever that data lives.**
- **Billing:** a $10 org budget and per-account budgets, with alerts at 85%
  and 100% actual and 100% forecast; daily anomaly alerts over $5.
- **Alerts** (`identity/alerts.tf`): email on every console sign-in by root or
  break-glass, from any region, and on any region being enabled or disabled.

## Break-glass

For when Identity Center is down or misconfigured. IAM and STS don't depend on it.

- **Who:** the IAM user `break-glass` in codazo-management, AdministratorAccess.
  Console only: it can't create access keys for itself, and without MFA it is
  denied everything. Both guards are policies on an admin user, so they stop
  mistakes, not a determined admin. Three passkeys are registered (YubiKey, MacBook, phone). The
  password is in Bitwarden; it and the passkeys were set by hand and are not in
  Terraform state.
- **Use:** sign in at the management account's IAM sign-in page as
  `break-glass`, with a passkey. To reach a member account, switch role to
  `AWSControlTowerExecution` in it.
- **Every sign-in emails an alert.** An unexpected one means someone has the password.
- **Lost passkeys:** add or replace one from a session that still has MFA. If
  all are lost, sign in as management's root user (its own passkeys) and reset
  them.
- **Test twice a year.** EventBridge Scheduler emails a reminder on 1 May and
  1 November with the steps: sign in with a passkey, open IAM, switch into
  codazo-sandbox, check the alert email arrived, then update the date below.

**Last tested: 23 Nov 2026.**

## Upgrades

- **Landing zone:** bump `version` in `landing-zone/` and apply. Then update the
  OU baselines in `org/baselines.tf`: `baseline_version`, and the baseline and
  Identity Center baseline ARNs if they changed (see the landing zone's release
  notes and `aws controltower list-baselines`).
- **Providers:** bump the `~>` constraint in the folder's `versions.tf`, run
  `terraform init -upgrade`, plan, and commit `.terraform.lock.hcl`.

## The Claude Code agent

Claude Code works in this repo as the Identity Center user `agent`, which is
only in the ReadOnly group (`identity/agent.tf`). It uses its own sso-session
and config file (`~/.aws/config-agent`, set through `AWS_CONFIG_FILE` in
`~/.claude/settings.json`). That file has only `*-readonly` profiles, so there
is no admin role to name. Every Bash command runs in the Claude Code sandbox,
which can read only the agent's SSO token.

- The agent plans, validates and reads; **it never applies**.
- **Known compromise: it can read every state file**, so it sees the account IDs
  and emails kept out of git. `terraform plan` needs state, so this is the price
  of letting the agent run `tfp`. Nothing secret is in state: the break-glass
  password and passkeys never reach it.
- Sign it in with `awslogin-agent`
  (`BROWSER=firefox AWS_CONFIG_FILE=~/.aws/config-agent aws sso login --sso-session codazo-agent`).
  It opens Firefox, which is signed in to the access portal as `agent`, so
  your own session in the main browser isn't touched.
- Inside the sandbox Terraform can't refresh an expired SSO token (it writes a
  temp file and renames it). Run any `aws` command first, which refreshes in
  place.
- Never run `TF_LOG=DEBUG` or `TRACE` unfiltered: it prints the SSO bearer token.
