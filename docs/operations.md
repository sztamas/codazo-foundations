# Operations

How to run codazo-foundations: the most common tasks first, then the rarer ones,
then how it all works, and last the steps Claude Code follows. What it is and
why are in the [README](../README.md) and [decisions.md](decisions.md).

## Everyday work

All the shortcuts live in `~/.zshrc`; [Profiles and
helpers](#profiles-and-helpers), below, says what they do.

Once per session, or when commands start complaining that the SSO session has
expired:

```sh
awslogin                     # signs your CLIs in, using the main Chrome browser
awslogin-agent               # signs in the Claude Code agent, using Firefox
```

Tango with Claude to turn your new idea into changes in the `.tf` files, then:

```sh
cd org                       # or any folder; direnv picks the profiles for it
tff                          # format everything, recursively
tfv                          # validate
tfp                          # plan, read-only
tfa                          # apply, as admin (prints "running as ...")
```

Or:

```sh
tfp -out=next.tfplan         # plan, read-only, saved to a file (gitignored)
tfa next.tfplan              # apply that plan as admin; no second prompt
```

Terraform refuses a saved plan as stale if the state changed after it was made.

When a change spans several folders, apply them in dependency order ([How it was
built, and what depends on what](#how-it-was-built-and-what-depends-on-what)).

Checks:

```sh
pre-commit run --all-files   # all the commit checks, without committing
scripts/check-drift.sh       # plan every folder, read-only: any drift?
scripts/check-drift.sh -v    # the same, and show the plans
```

Anything else:

```sh
tf <subcommand> [args]       # plain terraform, read-only
tf state list
tf output

tfadmin <subcommand> [args]  # terraform as admin, a sudo for tf if you will
tfadmin state rm ...
tfadmin import ...
```

## After changing a terraform.tfvars

Run `tff`, then refresh the backup in Bitwarden: copy everything, paste it over
the note, copy the saved note back out and check it.

```sh
scripts/tfvars-backup.sh --copy              # copy all, paste over the note
pbpaste | scripts/tfvars-backup.sh --check   # is the note up to date? (writes nothing)
```

Restoring from the note is under [tfvars](#tfvars), below.

## Setting up a new machine (macOS)

```sh
brew install pre-commit trivy gitleaks
pre-commit install            # hooks run on every commit from now on
pre-commit run --all-files    # the first run downloads the hooks
```

Then restore the tfvars from the Bitwarden note ([tfvars](#tfvars), below), add
the CLI profiles ([Profiles and helpers](#profiles-and-helpers)) and run `direnv
allow` in each folder with an `.envrc`.

## Using break-glass

For when Identity Center itself is broken.

- **Credentials:** the password is in Bitwarden; the passkeys are on the
  YubiKey and the phone.
- **Sign in** at the management account's IAM sign-in page as `break-glass`,
  with a passkey. To reach a member account, switch role to
  `AWSControlTowerExecution` in it.
- **Afterwards:** rotate the password, review what the session did in
  CloudTrail, and note the date and why the glass was broken.
- **The alerts** arrive by email and SMS, so expect both after signing in.
- **An unexpected sign-in alert:** a *Failure* means someone is trying the
  account; a *Success* means both the password and a passkey are compromised.
- **The alert emails:** their unsubscribe link deliberately doesn't work; why,
  and what to do when the subscription changes, is in [Break-glass alert
  subscription](#break-glass-alert-subscription). Never reply STOP to an alert
  SMS: see [Break-glass alert SMS](#break-glass-alert-sms).

## Testing break-glass, twice a year

EventBridge Scheduler sends a reminder, by email and SMS, on 1 May and 1
November. Sign in as break-glass with a passkey, open IAM, switch into
codazo-sandbox, check the sign-in alert arrived by both email and SMS (with
"MFA used: Yes"), then update the date below. If only one arrived, find out why
before calling the test passed. If a passkey is lost, replace it now, from a
session that still has MFA.

**Last tested: 23 Nov 2026.**

## Changes for Claude Code

Ask Claude Code for any of these: adding a member account, adding a Control
Tower control, making prod a data account, and provider, pre-commit hook or
landing zone upgrades. It follows [Instructions for Claude
Code](#instructions-for-claude-code), below. Your part is reviewing each plan
and running `tfa`, plus:

- **A new account:** the applies, console checks and profiles in [Adding a
  member account, in detail](#adding-a-member-account-in-detail) and [Its
  Terraform folder](#its-terraform-folder).
- **A landing zone upgrade:** read the release notes first.

## How it works

### Profiles and helpers

Access is through Identity Center (`codazo` sso-session in `~/.aws/config`).
Each account has a `<name>-readonly` profile and, except log-archive and audit,
a `<name>-admin` one, by short name: `mgmt`, `log-archive`, `audit`, `prod`,
`uat`, `sandbox`, `personal`.

direnv picks the profile per folder:

- the root `.envrc` sets `AWS_PROFILE=mgmt-readonly` and
  `TF_APPLY_PROFILE=mgmt-admin`;
- `accounts/<name>/.envrc` runs `source_up` and sets `<name>-readonly` /
  `<name>-admin`.

So plain `terraform` (and `tf`, `tfp`) always runs read-only. Plans still lock
normally: the ReadOnly permission set may write `*.tflock` objects in the state
bucket, and nothing else. Only `tfadmin`/`tfa` switch to the admin role, and I
run those myself, after reading the plan.

The helpers: `awslogin` is `aws sso login --sso-session codazo`; `tf`, `tfp`,
`tfi`, `tfv`, `tff` are aliases for `terraform`, `plan`, `init`, `validate` and
`fmt -recursive`. The admin ones, in a sketch:

```sh
tfadmin() { AWS_PROFILE="${TF_APPLY_PROFILE:-$AWS_PROFILE}" terraform "$@"; }
tfa() { tfadmin apply "$@"; }
```

Outside a direnv folder `TF_APPLY_PROFILE` is unset, so `tfa` falls back to the
current profile; nothing else in other repos changes.

### State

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

### How it was built, and what depends on what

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

### tfvars

**No account IDs or email addresses are committed**, in code, comments or docs.
The real values are in gitignored `terraform.tfvars` files, one per folder. Each
has a committed `terraform.tfvars.example` showing the variables.

**Backup:** all of them are in one Bitwarden Secure Note, `codazo-foundations
terraform.tfvars`, each under a `# ==== <path> ====` header.

```sh
scripts/tfvars-backup.sh --copy                       # refresh: copy all, paste over the note
pbpaste | scripts/tfvars-backup.sh --check            # is the note up to date? (writes nothing)
pbpaste | scripts/tfvars-backup.sh --restore          # write missing files, report any that differ
pbpaste | scripts/tfvars-backup.sh --restore --force  # also overwrite files that differ
```

Without the note, rebuild each file from its `.example`; the account IDs are in
the Organizations console.

### Pre-commit hooks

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

- A hook that fixed files in place (fmt, whitespace) fails the commit: review
  the changes, `git add` them and commit again.
- An accepted trivy finding goes in `.trivyignore`, with a comment saying why.
- No tflint; why is in [decisions.md](decisions.md#pre-commit-hooks-guard-every-commit).
- `git commit --no-verify` skips the hooks. Don't, unless a hook itself is
  broken.

### Break-glass alert subscription

The email subscription is confirmed with authentication, so the unsubscribe link
in the alert emails doesn't work: only someone with AWS credentials can remove
it. Otherwise one click on that link, by me by mistake or by anyone the email
reaches, would silently switch off the alert that's meant to catch a break-glass
sign-in. If a plan of `identity/` warns about `unsubscribe_needs_auth` (a new
email address, a replaced subscription), don't click the new confirmation link:
copy its `Token=` value and run, as admin, on one line:

```sh
aws sns confirm-subscription --region eu-central-1 --topic-arn <topic ARN> --token '<token>' --authenticate-on-unsubscribe true
```

The topic is `console-signin-alert` in management.

### Break-glass alert SMS

The SMS subscriptions come from `alert_phone_numbers` in
`identity/terraform.tfvars`. The account is in the SNS SMS sandbox, which only
sends to verified numbers, so verify a number once before adding it, as admin
in management and in the topic's region (eu-central-1):

```sh
aws sns create-sms-sandbox-phone-number --region eu-central-1 --phone-number +40700000000
aws sns verify-sms-sandbox-phone-number --region eu-central-1 --phone-number +40700000000 --one-time-password <code from the SMS>
```

Then add the number to `alert_phone_numbers`, plan and apply `identity/`, and
refresh the tfvars backup ([After changing a
terraform.tfvars](#after-changing-a-terraformtfvars)).

Replying STOP to any SMS from AWS opts the number out of all SMS from this
account. Nothing errors and the subscription still looks fine; the alerts just
stop arriving by SMS. The twice-yearly test catches it; to check, and to undo
it (allowed once every 30 days per number):

```sh
aws sns list-phone-numbers-opted-out --region eu-central-1
aws sns opt-in-phone-number --region eu-central-1 --phone-number +40700000000
```

If an SMS doesn't arrive and the number isn't opted out, SNS logs the reason
for every SMS, in eu-central-1, to the CloudWatch log group
`sns/eu-central-1/<account ID>/DirectPublishToPhoneNumber/Failure`:

```sh
aws logs tail sns/eu-central-1/<account ID>/DirectPublishToPhoneNumber/Failure --region eu-central-1 --since 1h
```

### The Claude Code agent

- Its config is `~/.aws/config-agent` (only `*-readonly` profiles), set through
  `AWS_CONFIG_FILE` in `~/.claude/settings.json`.
- `awslogin-agent` is `BROWSER=firefox AWS_CONFIG_FILE=~/.aws/config-agent aws
  sso login --sso-session codazo-agent`. Firefox is signed in to the access
  portal as `agent`, so your own session in the main browser isn't touched.
- Inside the sandbox Terraform can't refresh an expired SSO token (it writes a
  temp file and renames it). Run any `aws` command first, which refreshes in
  place.
- Never run `TF_LOG=DEBUG` or `TRACE` unfiltered: it prints the SSO bearer
  token.

## Instructions for Claude Code

The steps Claude Code follows when asked for one of these changes. Applies,
console work and anything as admin stay with me.

### Adding a member account, in detail

In dependency order. Account names below are like `codazo-<name>`; `<name>` is
the short name used for folders and profiles.

1. **Create it in `org/`.** Add an `aws_organizations_account` to
   `org/accounts.tf`, copying `sandbox`: name, `email =
   var.account_emails["<name>"]`, its OU as `parent_id`, `role_name =
   "AWSControlTowerExecution"`, `prevent_destroy` and `ignore_changes =
   [role_name]`. Add the root email (a new Gmail plus address) to
   `account_emails` in `org/terraform.tfvars`, then apply `org/`.
2. **Check it is enrolled** in Control Tower (console > Organization: state
   *Enrolled*). The OU's baseline and controls then cover it. If it isn't,
   re-register its OU. Enrollment also creates an Identity Center "Admin User"
   for the account email with a direct admin assignment: delete both, and don't
   accept the invitation. Unless it's a sandbox, delete its default VPCs in
   eu-central-1 and us-east-1; until they're gone, every plan of its folder
   warns (`no_default_vpcs`).
3. **Apply `identity/`.** No code change: every active account gets the ReadOnly
   and Admins assignments. If it will hold non-public data, see Prod as a data
   account in [Guardrails](#guardrails) first.
4. **Add its budget** to `local.account_budgets` in `billing/budgets.tf` and
   apply `billing/`. Until it's there, every plan of `billing/` warns
   (`every_account_has_a_budget`).
5. **Add CLI profiles:** `<name>-readonly` and `<name>-admin` in
   `~/.aws/config`, and `<name>-readonly` in `~/.aws/config-agent`.
6. **Refresh the tfvars backup** ([After changing a
   terraform.tfvars](#after-changing-a-terraformtfvars)).

#### Its Terraform folder

Every member account gets one, if only for the account baseline. log-archive and
audit are Control Tower's and get none.

1. **Let it reach its state:** add `"accounts/<name>" = { account =
   "codazo-<name>", sid = "Accounts<Name>" }` to `local.member_state` in
   `bootstrap/main.tf` and apply `bootstrap/`. It belongs there because
   `bootstrap/` owns the state bucket's policy; it looks up the account's ID by
   name, so the account must exist first (step 1 above).
2. **Create `accounts/<name>/`** with the same backend block as the others (key
   `accounts/<name>/terraform.tfstate`, `workspace_key_prefix =
   "accounts/<name>/env:"`, no `profile`) and `allowed_account_ids =
   [var.account_id]` on the provider. The ID goes in a new `terraform.tfvars`
   (with a committed `.example`); refresh the backup again.
3. **Add `accounts/<name>/.envrc`,** so direnv switches to that account's
   profiles instead of the management ones from the root `.envrc`, then run
   `direnv allow`:

   ```sh
   source_up
   export AWS_PROFILE=<name>-readonly
   export TF_APPLY_PROFILE=<name>-admin
   ```

4. **Call the account baseline** in its `main.tf`, then plan and apply:

   ```hcl
   module "baseline" {
     source = "../../modules/account-baseline"
   }
   ```

   Only a sandbox sets `keep_default_vpcs = true`.

### Guardrails

- **Adding a Control Tower control:** look up its catalog ID with the command in
  the header of `org/controls.tf` and add it to `local.controls`. The file also
  lists the controls skipped and why. Proactive controls are CloudFormation
  hooks and don't apply to Terraform.
- **Prod as a data account:** when prod starts storing anything that isn't
  public (customer data, backups, exports), add `codazo-prod` to
  `local.data_accounts` in `identity/identity_center.tf`, and first widen the
  deny to wherever that data lives: it covers only S3 today.

### Upgrades

- **Providers:** bump the `~>` constraint in the folder's `versions.tf`, run
  `tfi -upgrade`, plan, and commit `.terraform.lock.hcl`.
- **Pre-commit hooks:** `pre-commit autoupdate` bumps the hook versions; commit
  the result.
- **Landing zone:** bump `version` in `landing-zone/` and apply. Then update the
  OU baselines in `org/baselines.tf`: `baseline_version`, and the baseline and
  Identity Center baseline ARNs if they changed (see the landing zone's release
  notes and `aws controltower list-baselines`).
