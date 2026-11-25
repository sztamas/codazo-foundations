# Operations

How to run codazo-foundations day to day: commands, profiles, state, adding an
account, the tfvars backup, hooks, break-glass and upgrades. What it is and why
are in the [README](../README.md) and [decisions.md](decisions.md).

## Day to day

```sh
awslogin                             # once per session
awslogin-agent                       # sign in the Claude Code agent (approve in Firefox, as agent)

cd org                               # direnv picks the profiles for the folder
tfp                                  # plan, read-only
tfa                                  # apply, as admin (prints "running as ...")
tfadmin state rm ...                 # any other state-changing command, as admin

scripts/check-drift.sh               # plan every folder, read-only: any drift? (-v shows the plans)
pre-commit run --all-files           # all checks, without committing (they also run on git commit)
tfi -upgrade                         # after bumping a provider
```

More:

- how the profiles and helpers work: [Profiles and helpers](#profiles-and-helpers);
- a new account, and a Terraform folder for it: [Adding a member account](#adding-a-member-account).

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
and I run those myself, after reading the plan.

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
write state. No other key in the bucket is visible to them. Their backends set
`workspace_key_prefix = "accounts/<name>/env:"`, because Terraform lists
`<prefix>/` to find workspaces. With the default `env:`, listing `env:/` would
be denied, which Terraform tolerates with a warning; with their own prefix, the
listing simply succeeds.

Every plan writes and deletes a `.tflock` object, which leaves a delete marker
in the versioned bucket. The lifecycle rule expires old versions after 90 days,
and the markers once nothing is left behind them, so they clear themselves.

## How it was built, and what depends on what

The folders were built once, in this order. It is also the dependency order:
when a change spans several folders, apply them top to bottom, except that
`bootstrap/` needs a new account to exist in `org/` first (a new account:
`org/`, then `bootstrap/`, then its `accounts/<name>/` folder).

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
   don't accept the invitation. Unless it's a sandbox, delete its default VPCs
   in eu-central-1 and us-east-1.
3. **Apply `identity/`.** No code change: every active account gets the
   ReadOnly and Admins assignments. If it will hold non-public data, see
   [Prod as a data account](#guardrails) first.
4. **Add its budget** to `local.account_budgets` in `billing/budgets.tf` and
   apply `billing/`.
5. **Add CLI profiles:** `<name>-readonly` and `<name>-admin` in `~/.aws/config`,
   and `<name>-readonly` in `~/.aws/config-agent`.
6. **Refresh the tfvars note:** `tff`, then `scripts/tfvars-backup.sh --copy`
   and paste over the Bitwarden note. Then copy the saved note back out of
   Bitwarden and run `pbpaste | scripts/tfvars-backup.sh --check` (see
   [tfvars](#tfvars)).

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
- No tflint: `validate` and trivy cover correctness and security, and its AWS
  ruleset adds little for this repo's resources.
- `git commit --no-verify` skips the hooks. Don't, unless a hook itself is broken.

## Guardrails

- **Adding a Control Tower control:** look up its catalog ID with the command
  in the header of `org/controls.tf` and add it to `local.controls`. The file
  also lists the controls skipped and why. Proactive controls are
  CloudFormation hooks and don't apply to Terraform.
- **Prod as a data account:** when prod starts storing anything that isn't
  public (customer data, backups, exports), add `codazo-prod` to
  `local.data_accounts` in `identity/identity_center.tf`, and first widen the
  deny to wherever that data lives: it covers only S3 today.

## Break-glass

- **Credentials:** the password is in Bitwarden; the passkeys are on the
  YubiKey, the MacBook and the phone.
- **Use:** sign in at the management account's IAM sign-in page as
  `break-glass`, with a passkey. To reach a member account, switch role to
  `AWSControlTowerExecution` in it.
- **An unexpected sign-in alert:** a *Failure* means someone is trying the
  account; a *Success* means both the password and a passkey are compromised.
- **Alert subscription:** it is confirmed with authentication, so the unsubscribe
  link in the emails doesn't work. If a plan of `identity/` warns about
  `unsubscribe_needs_auth` (a new email address, a replaced subscription), don't
  click the new confirmation link: copy its `Token=` value and run, as admin, on
  one line:
  `aws sns confirm-subscription --region eu-central-1 --topic-arn <topic ARN> --token '<token>' --authenticate-on-unsubscribe true`.
  The topic is `console-signin-alert` in management.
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

- Its config is `~/.aws/config-agent` (only `*-readonly` profiles), set through
  `AWS_CONFIG_FILE` in `~/.claude/settings.json`.
- Sign it in with `awslogin-agent`
  (`BROWSER=firefox AWS_CONFIG_FILE=~/.aws/config-agent aws sso login --sso-session codazo-agent`).
  It opens Firefox, which is signed in to the access portal as `agent`, so
  your own session in the main browser isn't touched.
- Inside the sandbox Terraform can't refresh an expired SSO token (it writes a
  temp file and renames it). Run any `aws` command first, which refreshes in
  place.
- Never run `TF_LOG=DEBUG` or `TRACE` unfiltered: it prints the SSO bearer token.
