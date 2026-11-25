# Decisions

Why codazo-foundations looks the way it does. Each entry gives the decision,
the reason, and what was considered instead. The [README](../README.md) says
what it is and [operations.md](operations.md) how to operate it; the
step-by-step build plan is in the private `codazo-notes` repo
(`aws-organization-plan.md`).

Built November 2026 for Codazo Tech SRL, a one-person company. That shapes most
of the choices: cheap, small, and safe to run alone.

## Reading

What I read or skimmed before starting, and what each one decided:

| Doc | Took from it |
| --- | --- |
| [Organizing Your AWS Environment Using Multiple Accounts](https://docs.aws.amazon.com/whitepapers/latest/organizing-your-aws-environment/organizing-your-aws-environment.html) (AWS whitepaper) | One account per purpose; OUs group accounts by the guardrails they need |
| [Recommended OUs and accounts](https://docs.aws.amazon.com/whitepapers/latest/organizing-your-aws-environment/recommended-ous-and-accounts.html) | The OU layout, trimmed to Security, Workloads and Sandbox (plus Personal) for a one-person company |
| [How AWS Control Tower works](https://docs.aws.amazon.com/controltower/latest/userguide/how-control-tower-works) | What the landing zone creates: shared accounts, baselines, controls, Identity Center |
| [Control Tower landing zone API prerequisites](https://docs.aws.amazon.com/en_us/controltower/latest/userguide/lz-api-prereques.html) | What to check in an existing organization first (Config recorders, trails, Identity Center) |
| [Prescriptive Guidance: Create a landing zone](https://docs.aws.amazon.com/prescriptive-guidance/latest/transitioning-to-multiple-aws-accounts/create-landing-zone.html) | The order of work; it also suggests names like log-archive-prod and security-tooling-prod, which I didn't use |

## Organization

### Control Tower, set up first

**Decision:** launch a Control Tower landing zone before building anything else.

**Why:** it gives the log-archive and audit accounts, an org-wide CloudTrail
and Config, region deny and Identity Center in one step, and it is much easier
to start with than to retrofit onto an existing organization. Control Tower
itself is free; the Config and CloudTrail it turns on cost a little.

**Instead:** plain Organizations with hand-built logging and SCPs: more code,
and the same result.

### Console launch, then import into Terraform

**Decision:** launch the landing zone in the console, then import it and
everything it made. From then on Terraform owns everything.

**Why:** the console launch creates the log-archive and audit accounts itself.
Creating them through the API means doing that by hand first.

### One account per purpose, in four OUs

**Decision:** management at the root; Security (log-archive, audit), Workloads
(prod, uat), Sandbox (sandbox) and Personal (personal).

**Why:** AWS's recommended OU layout, trimmed for one person. Each account is
its own blast radius and its own budget. Personal files get their own account
and OU, so company guardrails and access never mix with them.

**Instead:** AWS's fuller layout (Infrastructure, shared services,
`log-archive-prod`-style names): more accounts than there is anything to put
in them.

### The management account stays empty

**Decision:** management holds only the organization, Identity Center, billing
and the Terraform state. Its old S3 buckets moved to sandbox and personal.

**Why:** SCPs and Control Tower controls never apply to the management
account, so anything there is unguarded.

### Two regions

**Decision:** home region eu-central-1 (Frankfurt), plus us-east-1; region deny
blocks every other region in member accounts.

**Why:** Romania has no AWS region; Frankfurt is close, and CloudFront serves
visitors from its Bucharest edge anyway. us-east-1 is needed for CloudFront's
ACM certificates and some global services. The home region can't be changed
later.

**Limit:** region deny is a landing zone setting, enabled in the console. The
landing zone manifest has no field for it, so Terraform doesn't manage it; the
code only sets the governed regions. Control Tower enforces it with one
`aws-guardrails-*` SCP per OU. Managing it per OU through the control
`CT.MULTISERVICE.PV.1` would bring it into code.

## Terraform

### Small roots, split by expected rate of change

**Decision:** one folder per concern (bootstrap, landing-zone, org, identity,
billing) and one per member account, each with its own state.

**Why:** a plan stays quick, a mistake stays inside one folder, and the folders
that almost never change (bootstrap, landing-zone) are rarely touched.

**Instead:** one big root: every plan touches everything.

### State in the management account

**Decision:** one S3 bucket in management, one key per folder, S3-native
locking (`use_lockfile`, no DynamoDB). Member-account folders reach only their
own key, through the bucket policy; their backends set
`workspace_key_prefix = "<folder>/env:"`, so even workspace listing stays
inside that key. Leftover delete markers expire, since the lock files leave one
on every plan in a versioned bucket.

**Why:** there is no other account it naturally belongs to yet. Moving it later
to an infrastructure account means a new bucket, a backend edit and
`-migrate-state` per folder, and the bucket policy extended to the management
roles: a planned afternoon, not a rebuild.

**Instead:** a separate infrastructure account, or a state bucket per account.

### Credentials from the environment, read-only by default

**Decision:** providers never name a profile. direnv sets a `*-readonly`
`AWS_PROFILE` per folder, and only `tfa`/`tfadmin` switch to `*-admin`. Every
provider sets `allowed_account_ids` and `default_tags` (`ManagedBy`, `Repo`,
`Folder`).

**Why:** a plan can never change anything, an apply is always deliberate, and a
folder can't run against the wrong account by mistake. The tags lead from any
resource in the console back to its code and state.

### No IDs or emails in git

**Decision:** account IDs and email addresses live only in gitignored
`terraform.tfvars` files, backed up to one Bitwarden note.

**Why:** the repo can be shared without exposing them. A shared file for values
repeated across folders was considered and left out: not worth the indirection
for seven files.

### Pre-commit hooks guard every commit

**Decision:** fmt, validate, trivy (HIGH and CRITICAL), gitleaks and our own
check for account IDs and emails run on every commit. Commits are authored with
the GitHub noreply address.

**Why:** once the repo is public, one slip, such as a pasted plan output or an ARN in
a comment, is published at once. A hook catches it before it leaves the machine.

**Instead:** tflint, dropped: no Homebrew formula, and its AWS rules mostly
check EC2 values this repo doesn't have. Customer managed KMS keys, which trivy
asks for on the buckets and the alert topic: they add cost and key policies on
top of access that bucket policies and IAM already control (`.trivyignore`).

## Access

### Identity Center only, through groups

**Decision:** people sign in through Identity Center. Permission sets are
assigned to groups (Admins, ReadOnly, Billing), never directly to users.
Admin sessions last 1 hour, read-only 8 hours.

**Why:** no long-lived credentials on the laptop (short-lived sessions instead
of access keys), and access is visible in one place. Control Tower's per-account
"Admin User" users and direct assignments were removed.

### A read-only permission set that can run plans

**Decision:** a custom ReadOnlyAccess permission set: the AWS-managed
ReadOnlyAccess policy, plus Control Tower reads, plus writing `*.tflock`
objects in the state bucket.

**Why:** Control Tower's AWSReadOnlyAccess uses ViewOnlyAccess, which can't read
SCPs, bucket policies or the landing zone, so plans would have needed admin.

### Read-only can't download S3 data

**Decision:** ReadOnly sessions can't download S3 objects in "data accounts",
currently only personal.

**Why:** read-only should mean "can inspect the setup", not "can read my
files". Prod joins the list the day it stores anything that isn't public.

**Limit:** only S3. The managed ReadOnlyAccess policy still reads DynamoDB
items, CloudWatch Logs events, SSM parameter values and Lambda code. Personal
has only a bucket, so S3 is enough today; the deny gets widened to the other
services before an account that uses them joins the list.

### One break-glass IAM user

**Decision:** the only IAM user is `break-glass` in management: console only,
AdministratorAccess, denied everything without MFA, can't create access keys
for itself. Every sign-in sends an email. It is tested twice a year, with a
reminder.

**Why:** IAM and STS keep working when Identity Center is down or misconfigured.
The password and passkeys were set by hand, so they never reach Terraform state.

**Detail:** console sign-ins are logged in the region of the nearest sign-in
endpoint (eu-north-1 from Romania), so every enabled region forwards sign-in
events to the alert.

**Limit:** the guards are policies on an admin user, so they are speed bumps:
break-glass could remove them. Management is outside SCPs, so break-glass, and
the Admins role there, could still create another IAM user with keys. The
backstop is the sign-in alert: break-glass can't be used without an email
arriving.

### No IAM users in member accounts

**Decision:** an SCP on Workloads, Personal and Sandbox denies `iam:CreateUser`,
`iam:CreateAccessKey` and `iam:CreateLoginProfile`, except for Control Tower's
own roles.

**Why:** "no long-lived credentials" should be enforced, not just true today.
People come in through Identity Center and workloads use roles, so nothing
legitimate needs an IAM user there. Security is left to Control Tower, and
management (where break-glass lives) is outside SCPs anyway.

**Instead:** a Config rule flagging IAM users: it reports after the fact.

### Alerts only on what should never happen

**Decision:** sign-in alerts go out only for console sign-ins by root or
break-glass. Nothing alerts on admin sessions through Identity Center or on
`sts:AssumeRoot`. A separate alert reports any region being enabled or
disabled from the management account, since only two regions are meant to be
in use. Changes made inside member accounts aren't watched: only I hold admin
there, and region deny blocks using any other region anyway.

**Why:** there is one admin, so every admin session is expected, and an email
on each `tfa` would soon be ignored. AssumeRoot can only be called from
management with admin rights: by me, or by break-glass, whose sign-in already
alerts. Anyone else able to call it already holds admin in management and
doesn't need it. An alert is worth having when it fires on something that
shouldn't happen at all.

### Passkeys, three of them, no TOTP

**Decision:** root, break-glass and the Identity Center user each have a
YubiKey, a MacBook passkey and a phone passkey. Authenticator apps are off.

**Why:** three factors that don't depend on the same cloud account, so losing
any one is an inconvenience, not a lockout. Passkeys can't be phished.

### Centralized root access

**Decision:** member accounts have no root credentials. Root-only tasks use a
short `sts:AssumeRoot` session from management.

**Why:** six fewer root users to protect. Only management's root can sign in.

### The Claude Code agent is its own read-only user

**Decision:** Claude Code runs as the Identity Center user `agent`, which is only
in ReadOnly, with its own sso-session and config file, inside the Claude Code
sandbox, which can read only the agent's token.

**Why:** with one shared `aws sso login`, any process on the Mac could use
every role I have, admin included. A separate identity makes "the agent never
applies" a fact, not a promise, and every apply, after reviewing its changes,
is mine.

**Known compromise:** the agent can read every state file in the state bucket,
so it sees the account IDs and emails that are kept out of git. That is the
price of letting it run `terraform plan`, which needs state. State holds no
secrets: the break-glass password and passkeys were set by hand and never
reach it.

**Instead:** deny rules on reading `*.tfvars` and state: they would break plans,
and the identity and sandbox are the real boundary.

## Guardrails

### A few controls, not a compliance programme

**Decision:** 11 optional Control Tower controls on every OU: preventive ones
for root access keys, public EBS snapshots and AMIs, and S3 (org principals
only, HTTPS only); detective ones for public S3, SSH and other common ports
(FTP, RDP, MySQL) open to the world, and unencrypted EBS.

**Why:** they stop the expensive or unrecoverable mistakes. Everything else is
noise for a one-person org.

**Skipped:**

- restrict the root user: members have no root credentials, and it may block `sts:AssumeRoot`;
- root MFA: members have no root password, so it only reports noise;
- S3 header-auth only (`CT.S3.PV.2`): breaks presigned URLs;
- S3 TLS 1.3 (`CT.S3.PV.3`): some clients can't do it;
- proactive controls: they are CloudFormation hooks and never see Terraform.

### Budgets sized for actual spend

**Decision:** a $10 org budget and $2–5 per account; anomaly alerts at $5
impact.

**Why:** AWS's anomaly default ($100 and 40%) would never fire at this spend.
Small numbers catch a mistake within a day.

### No default VPCs, except in sandbox

**Decision:** default VPCs deleted in management (every region), prod, uat and
personal. Sandbox keeps its two for quick experiments.

**Why:** nothing should launch into a network nobody designed. Real workloads
get their own VPC in Terraform.

## Open items

- [ ] **Check CloudTrail for admin use:** `AWSReservedSSO_AdministratorAccess_…`
  sessions should appear only when you meant to act as admin.
- [ ] **Prod as a data account:** when prod stores anything that isn't public
  (customer data, backups, exports), add `codazo-prod` to `local.data_accounts`
  in `identity/identity_center.tf` and apply `identity/`. First widen
  `NoDataReadsInDataAccounts` to the services that hold the data (DynamoDB,
  Logs, SSM...): it covers only S3 today.
- [ ] **Delegated Identity Center administration:** not yet, on purpose. With
  one administrator and no shared-services account, there is nowhere better to
  put it. Worth it once someone else manages access, CI applies `identity/`,
  or a shared-services account exists.
- **Recurring: test break-glass** every 1 May and 1 November (an email reminder
  arrives); see [operations.md](operations.md#break-glass).
