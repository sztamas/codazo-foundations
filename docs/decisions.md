# Decisions

Why codazo-foundations looks the way it does. Each entry gives the decision,
the reason, and, where there was a real alternative, what was considered
instead. The [README](../README.md) says
what it is and [operations.md](operations.md) how to operate it; the
step-by-step build plan is in the private `codazo-notes` repo
(`aws-organization-plan.md`).

Built November 2026 for Codazo Tech SRL, a one-person company. That explains
most of what follows: it has to be cheap and small, and I have to be able to run
it alone without hurting myself.

## Reading

What I read or skimmed before starting, and what I took from each:

| Doc | Took from it |
| --- | --- |
| [Organizing Your AWS Environment Using Multiple Accounts](https://docs.aws.amazon.com/whitepapers/latest/organizing-your-aws-environment/organizing-your-aws-environment.html) (AWS whitepaper) | One account per purpose; OUs group accounts by the guardrails they need |
| [Recommended OUs and accounts](https://docs.aws.amazon.com/whitepapers/latest/organizing-your-aws-environment/recommended-ous-and-accounts.html) | The OU layout, trimmed to Security, Workloads and Sandbox (plus Personal) for a one-person company |
| [How AWS Control Tower works](https://docs.aws.amazon.com/controltower/latest/userguide/how-control-tower-works) | What the landing zone creates: shared accounts, baselines, controls, Identity Center |
| [Control Tower landing zone API prerequisites](https://docs.aws.amazon.com/en_us/controltower/latest/userguide/lz-api-prereques.html) | What to check in an existing organization first (Config recorders, trails, Identity Center) |

## Organization

### Control Tower, set up first

**Decision:** launch a Control Tower landing zone before adding any member accounts.

**Why:** it gives the log-archive and audit accounts, an org-wide CloudTrail
and Config, region deny and Identity Center in one step, and it is much easier
to start with than to retrofit onto an existing organization. Control Tower
itself is free; the Config and CloudTrail it turns on cost a little.

**Instead:** plain Organizations, with logging and SCPs built by hand. Same
result, more code.

### Console launch, then import into Terraform

**Decision:** launch the landing zone in the console, then import it and
everything it made. From then on Terraform owns everything.

**Why:** it's the pragmatic route. The console launch creates the log-archive
and audit accounts and the IAM roles Control Tower needs. Launching through the
API, and so from Terraform, means creating all of those by hand first. Importing
afterwards ends in the same place, everything in code, for far less work.

**Limit:** a few settings stay outside Terraform: region deny (see
[Two regions](#two-regions)), my own Identity Center user, and Identity Center's
MFA settings (passkeys only). Terraform only looks my user up by name: it has to
exist before Terraform can run, and one user that rarely changes isn't worth
managing in code.

### One account per purpose, in four OUs

**Decision:** management at the root; Security (log-archive, audit), Workloads
(prod, uat), Sandbox (sandbox) and Personal (personal).

**Why:** AWS's recommended OU layout, trimmed for one person. Each account is
its own blast radius and its own budget. Personal files get their own account
and OU, so they sit outside the company accounts' blast radius, with the same
guardrails.

**Instead:** AWS's fuller layout (Infrastructure, shared services,
`log-archive-prod`-style names): more accounts than there is anything to put
in them.

### The management account stays empty

**Decision:** management holds only the organization, Identity Center, billing,
the Terraform state, and the break-glass user with its alerts. Its old S3 buckets
moved to sandbox and personal.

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

**Why:** a plan stays quick, a mistake stays inside one folder, and the two
folders that almost never change, bootstrap and landing-zone, stay out of
everyday plans.

### State in the management account

**Decision:** one S3 bucket in management, one key per folder, S3-native
locking (`use_lockfile`, no DynamoDB). Member-account folders reach only their
own key, through the bucket policy; how that works is in
[operations.md](operations.md#state).

**Why:** there is no other account it naturally belongs to yet. Moving it later
to an infrastructure account means a new bucket, a backend edit and
`-migrate-state` per folder, and the bucket policy extended to the management
roles: a planned afternoon, not a rebuild.

### Credentials from the environment, read-only by default

**Decision:** providers never name a profile. direnv sets a `*-readonly`
`AWS_PROFILE` per folder, and only `tfa`/`tfadmin` switch to `*-admin`. Every
provider sets `allowed_account_ids` and `default_tags` (`ManagedBy`, `Repo`,
`Folder`).

**Why:** the default credentials can't change anything, so a stray apply,
destroy or `state rm` fails, and every change is a deliberate `tfa`.
And no folder can run against the wrong account by mistake. The tags lead from any
resource in the console back to its code and state.

### No IDs or emails in git

**Decision:** account IDs and email addresses live only in gitignored
`terraform.tfvars` files, backed up to one Bitwarden note.

**Why:** the repo can be shared without exposing them. I thought about one
shared file for the values several folders repeat, and decided seven files
weren't worth the indirection.

### Pre-commit hooks guard every commit

**Decision:** fmt, validate, trivy (HIGH and CRITICAL), gitleaks and my own
check for account IDs and emails run on every commit. Commits are authored with
the GitHub noreply address.

**Why:** once the repo is public, one slip, such as a pasted plan output or an ARN in
a comment, is published at once. A hook catches it before it leaves the machine.

**Instead:** tflint. `validate` and trivy already cover correctness and
security, and its AWS ruleset adds little for this repo's resources, so it isn't
worth another tool to keep updated. Customer managed KMS keys, which trivy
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
for itself. Every sign-in sends an email and an SMS. It is tested twice a
year, with a reminder.

**Why:** IAM and STS keep working when Identity Center is down or misconfigured.
The password and passkeys were set by hand, so they never reach Terraform state.

**Detail:** console sign-ins aren't logged in one fixed region. Root sign-ins
land in us-east-1, us-east-2 or us-west-2, and IAM-user sign-ins in one of
several regions depending on the endpoint, so every enabled region forwards
sign-in events to the alert. The alert also depends on Control Tower's
organization trail: EventBridge only gets these CloudTrail events while a trail
is logging.

**Limit:** the guards are policies on an admin user, which makes them speed
bumps. Break-glass could remove them, and since SCPs don't reach management, it
or the Admins role there could still create an IAM user with keys. The real
backstop is the alerts. Nobody signs in as break-glass, or creates an IAM user,
access key or console password in management, without me getting an email
and an SMS.
The email subscription was confirmed with authentication, so its
unsubscribe link doesn't work, and a check in Terraform warns if that is ever
undone.

### No IAM users in member accounts

**Decision:** an SCP on Workloads, Personal and Sandbox denies `iam:CreateUser`,
`iam:CreateAccessKey` and `iam:CreateLoginProfile`, except for Control Tower's
own roles.

**Why:** it's true today that nothing in a member account has long-lived
credentials. The SCP keeps it true.
People come in through Identity Center and workloads use roles, so nothing
legitimate needs an IAM user there. Security is left to Control Tower, and
management (where break-glass lives) is outside SCPs anyway.

**Instead:** a Config rule that flags IAM users. It only tells me after the fact.

### Alerts only on what should never happen

**Decision:** sign-in alerts go out only for console sign-ins by root or
break-glass. Nothing alerts on admin sessions through Identity Center or on
`sts:AssumeRoot`. A separate alert reports any region being enabled or
disabled from the management account, since only two regions are meant to be
in use. A third reports any IAM user, access key or console password created or
changed in management (`CreateUser`, `CreateAccessKey`, `CreateLoginProfile`,
`UpdateLoginProfile`): break-glass is the only IAM user, and SCPs don't reach
management, so this is how a stolen admin session would make itself permanent.
Changes made inside member accounts aren't watched: only I hold admin there,
region deny blocks using any other region, and an SCP blocks IAM users.

**Why:** there is one admin, so every admin session is expected, and an email
on each `tfa` would soon be ignored. AssumeRoot can only be called from
management with admin rights: by me, or by break-glass, whose sign-in already
alerts. Anyone else able to call it already holds admin in management and
doesn't need it.

### Alerts by email and SMS

**Decision:** every alert goes out by both email and SMS, as two subscriptions
on the same SNS topic.

**Why:** different providers and different devices, so one channel failing (a
spam filter, a full mailbox, a provider outage, a lost phone) doesn't silence
an alert. SMS costs cents a month at this volume, in the SNS SMS sandbox with a
spend limit.

**Limit:** it only covers delivery from SNS onwards. The pipeline upstream of
the topic (CloudTrail, the organization trail, EventBridge rules and
forwarders) is still a single path, and a break there silences both channels
at once. The twice-yearly break-glass test is what checks the whole path.

### Passkeys, no TOTP

**Decision:** root and break-glass each have a YubiKey and a phone passkey;
the Identity Center user also has a MacBook passkey. Authenticator apps are off.

**Why:** two passkeys that don't depend on the same cloud account, so losing
either is an inconvenience, not a lockout. No device holds both the root or
break-glass password and a passkey for it. Passkeys can't be phished.

### Centralized root access

**Decision:** member accounts have no root credentials. Root-only tasks use a
short `sts:AssumeRoot` session from management.

**Why:** six fewer root users to protect. Only management's root can sign in.

### The Claude Code agent is its own read-only user

**Decision:** Claude Code runs as its own Identity Center user, `agent`, which is
in ReadOnly and nothing else. It has its own sso-session and config file, and
runs inside the Claude Code sandbox, which can read only the agent's token.

**Why:** with one shared `aws sso login`, any process on the Mac could use
every role I have, admin included. With its own identity, nothing the agent
runs can change anything in AWS. I review its changes and run every apply
myself.

**Limit:** this guards against mistakes, not against an agent that misbehaves.
It can still write files that I later run with my own credentials: Terraform
code, provider binaries and lock files, `scripts/`, the pre-commit hooks. My
review of each change is the real boundary; tightening the sandbox is an
[open item](#open-items).

**Known compromise:** the agent can read every state file in the state bucket,
so it sees the account IDs and emails that are kept out of git. That is the
price of letting it run `terraform plan`, which needs state. State holds no
secrets: the break-glass password and passkeys were set by hand and never
reach it.

**Instead:** deny rules on reading `*.tfvars` and state: they would break plans,
and the identity and sandbox are what keep the agent's credentials read-only.

## Guardrails

### A few controls, not a compliance programme

**Decision:** 11 optional Control Tower controls on every OU: preventive ones
for root access keys, public EBS snapshots and AMIs, and S3 (org principals
only, HTTPS only); detective ones for public S3, SSH and other common ports
(FTP, RDP, MySQL) open to the world, and unencrypted EBS.

**Why:** they stop the expensive or unrecoverable mistakes. Everything else is
noise for a one-person org.

**Skipped:**

- restrict the root user: by default it denies everything inside an `sts:AssumeRoot` session,
  which is the only root access members have; with the exemption set, it would deny nothing here;
- root MFA: members have no root password, so it only reports noise;
- S3 header-auth only (`CT.S3.PV.2`): breaks presigned URLs;
- S3 TLS 1.3 (`CT.S3.PV.3`): some clients can't do it;
- proactive controls: they are CloudFormation hooks and never see Terraform.

### Budgets sized for actual spend

**Decision:** a $10 org budget and $2–5 per account; anomaly alerts at $5
impact.

**Why:** AWS's default thresholds are made for far bigger bills and would never
fire here. Budgets update up to three times a day, so they catch a mistake first.
Anomaly detection is slower: an anomaly can take up to a day to be detected and
arrives in the next daily summary, and a newly used service needs about ten days
of history before it is evaluated.

### No default VPCs, except in sandbox

**Decision:** default VPCs deleted in every region of management, and in the two
governed regions of prod, uat and personal; the rest are unusable behind region
deny. Sandbox keeps all of its own for quick experiments.

**Why:** nothing should launch into a network nobody designed. Real workloads
get their own VPC in Terraform.

**Limit:** deleting them stays a manual step when an account is added, since
Terraform's default-VPC resource adopts a VPC rather than deleting it. The
account baseline's `no_default_vpcs` check warns in every plan of an account
folder while one exists, so a forgotten one doesn't go unnoticed.

### An account baseline in every member account

**Decision:** every member account's folder calls `modules/account-baseline`:
S3 Block Public Access for the whole account, EBS encryption by default in both
governed regions, and the default-VPC check. Not in management, by choice; its
only bucket, the state bucket, blocks public access itself. Not in log-archive
and audit, which are Control Tower's.

**Why:** these are settings of the account, not of any one resource.
`modules/private-bucket` can't protect a bucket made some other way, and the
`AWS-GR_ENCRYPTED_VOLUMES` control only reports an unencrypted volume after it
exists. Both settings are free and change nothing that exists today.

**Instead:** CloudFormation StackSets, which would reach new accounts by
themselves, but as a second deployment tool next to Terraform.

## Workloads

### Infrastructure here, content in its own repos

**Decision:** workload infrastructure lives in the account folders of this repo
(`accounts/uat`, `accounts/prod`), built from shared modules. The repos for
tamas-szabo.com and its demo apps hold only content and its build, and deploy it
into the buckets made here.

**Why:** one place for everything that exists in AWS, with the state, profiles
and checks already set up for it. Content changes far more often than
infrastructure, and a blog post shouldn't need a Terraform plan.

**Instead:** a Terraform root inside each workload repo. More state keys and
profiles to manage, and infrastructure spread across repos.

### Static sites: private S3 behind CloudFront

**Decision:** `modules/static-site`: a private bucket read only by its own
CloudFront distribution through origin access control. No S3 website hosting.
A CloudFront Function serves `index.html` for directory paths and redirects
`/app` to `/app/`. The same module in uat and prod, so UAT is a real copy of prod.

**Why:** the bucket stays private, which the account baseline and the
`CT.S3.PV.4` resource control policy require anyway. A CloudFront Function, not
Lambda@Edge: it is enough for URL rewrites, is cheaper, and has no replicas in
regions that region deny blocks.

**Limit:** no WAF (`.trivyignore`): static files have nothing behind them to
protect, and a web ACL would cost more than the account's budget.

### UAT stays out of search engines

**Decision:** UAT sends `X-Robots-Tag: noindex, nofollow` with every response
(the module's `noindex`). The module has its own response headers policy, with the
same security headers as AWS's managed one plus this header where it's on.
Prod uses the same policy without it.

**Why:** UAT is a full copy of the public site, and search engines should list
only prod. A header, set in the infrastructure, covers every file, the demo
apps included, and no content deploy can remove it. A distribution takes only
one response headers policy, and a managed one can't be extended.

**Instead:** a `robots.txt` that disallows everything. It stops crawling, but a
disallowed URL can still be listed when other sites link to it, and it is
content that a site deploy could overwrite.

### Missing pages: S3's 403 shown as a 404 page

**Decision:** the distribution turns S3's 403 into a 404 status and serves the
site's `/404.html`. CloudFront still may only read objects, not list the bucket.

**Why:** without `s3:ListBucket`, S3 answers a missing object with 403
`AccessDenied` XML, which is what visitors with a stale link would see. A
custom error response is the only way to change that status, and it needs a
page to serve, so every site deploy must include `/404.html`.

**Limit:** a real 403, say from a broken origin access control, also shows as a
404. The bucket never serves anything a visitor may not see, so this only costs
a clearer error while debugging.

**Instead:** granting CloudFront `s3:ListBucket`. S3 would then return a real
404, but still as raw XML, and a request that ever reached the bucket's root
would return a listing of every file in it.

### Content repos deploy through GitHub OIDC roles

**Decision:** each account that receives deploys has a GitHub OIDC provider, and
each content repo gets its own role from `modules/github-deploy-role`. Only
workflow runs on one branch of that repo can assume it: `next_release` in UAT,
`main` in prod. The role can sync files into its part of the bucket and
invalidate the distribution, nothing else.

**Why:** these are the first non-human identities that can write, so they get
the least they need. GitHub signs a token for each workflow run and AWS trades
it for credentials that last an hour at most. No access key exists to leak, and
the SCP wouldn't allow one anyway. Checking the branch in the trust policy
means a pull request, another branch or a fork can't deploy. The trust policy
also checks the owner's and the repo's numeric IDs, from GitHub's immutable
subject format, so a repo deleted and recreated under the same name can't
deploy either. Repos created before GitHub made that format the default are
switched to it before they get a role, so every role trusts the same format.

**Instead:** access keys in GitHub secrets, which the SCP denies in member
accounts. Or one shared deploy role for all repos, which would let a demo app's
workflow overwrite the site.

### The site and the demo apps share a bucket, split by prefix

**Decision:** the Hugo site owns everything in the bucket except `demos/*/*`,
and each demo app owns `demos/<name>/`. The site's role has an explicit deny on
`demos/*/*`, and its sync excludes the same pattern, which also keeps
`--delete` away from it. The site still owns the `/demos/` list page itself.

**Why:** one bucket and one distribution per environment keep the setup
simple, and the apps keep their URLs under the site's domain. The deny makes
the split hold even if a workflow's sync command is wrong.

**Limit:** IAM can't limit an invalidation to a path, so every role can
invalidate the whole distribution. The worst case is a slower site for a
moment while caches refill, not changed content.

### DNS stays at Porkbun

**Decision:** tamas-szabo.com's DNS stays at Porkbun for now. Certificate
validation records and the site records are added there by hand.

**Why:** smallest change; mail (Zoho) and everything else keep working as they
are. Whether to move to Route 53 is an [open item](#open-items).

## Open items

- [ ] **Check CloudTrail for admin use:** `AWSReservedSSO_AdministratorAccess_…`
  sessions should appear only when I meant to act as admin.
- [ ] **Tighten the agent's sandbox:** review what the agent can write that I
  later run with admin credentials, and take it out of the sandbox's write
  access: `.terraform/` folders, lock files and `~/.terraform.d` (Terraform uses
  its `plugins/` folder as a local provider mirror), `scripts/`,
  `.pre-commit-config.yaml` and `.envrc`. Also consider giving the agent its own
  `TF_DATA_DIR` and plugin cache, setting `provider_installation { direct {} }`
  in `~/.terraformrc`, and applying only saved plans.
- [ ] **Prod as a data account:** when prod stores anything that isn't public;
  the steps are in [operations.md](operations.md#guardrails).
- [ ] **Delegated Identity Center administration:** not yet, on purpose. With
  one administrator and no shared-services account, there is nowhere better to
  put it. Worth it once someone else manages access, CI applies `identity/`,
  or a shared-services account exists.
- [ ] **GuardDuty:** nothing watches for a stolen admin session today. Try
  foundational threat detection org-wide, delegated to audit, with the optional
  plans (S3 Protection, EKS, Runtime, RDS, Lambda, Malware) off. Check the cost
  estimate on its usage page during the 30-day trial, then keep it in Terraform
  or record why not.
- [ ] **Readable alert emails:** the sign-in and region alerts arrive as one
  quoted line under "AWS Notification Message" (raw SNS email from an
  EventBridge input transformer). Move them to AWS User Notifications
  (`aws_notifications_*`, `aws_notificationscontacts_email_contact`) in
  `modules/signin-alert/` for formatted emails with a real subject. Re-run the
  break-glass test afterwards to check the alert still arrives.
- [ ] **tamas-szabo.com DNS:** decide whether to move the zone from Porkbun to
  Route 53 ($0.50/month), so certificate validation and site records are in
  Terraform. If so, the zone goes in prod, with `uat.tamas-szabo.com`
  delegated to a zone in uat. Copy the Zoho MX, SPF and DKIM records first.
- [ ] **Tamper-proof CloudTrail:** any admin in management (break-glass, or an
  admin session through Identity Center) can stop or delete the organization
  trail, and through `AWSControlTowerExecution` delete logs in the log archive
  bucket. Event history keeps 90 days of management events either way. Stopping
  the trail also silences every other alert, since EventBridge only gets
  CloudTrail events while a trail is logging.
  - [x] An alert on `StopLogging`, `DeleteTrail`, `UpdateTrail` and
    `PutEventSelectors` in management, next to the other alerts
    (`modules/signin-alert/`). It catches the obvious case: a trail stopped or
    changed by mistake, or by someone who doesn't know about the alert.
  - No more alerts beyond that. An admin can switch an alert off before acting
    (delete the rule, remove the subscriptions), and alerting on that only moves
    the problem one step. Taking rights away from break-glass doesn't help
    either: it must be able to fix anything, its sign-ins already alert, and an
    Identity Center admin session has the same rights.
  - [ ] The real fix: S3 Object Lock (compliance mode) on the log archive
    bucket, so that no one, root included, can delete a log, whatever else they
    do. It can be turned on for an existing bucket, and versioning is already
    on. Keep the retention at or under Control Tower's 365-day lifecycle, or
    locked logs outlive it and pile up. Check first whether Control Tower
    reports it as drift.
- **Recurring: test break-glass** every 1 May and 1 November (a reminder arrives
  by email and SMS); see [operations.md](operations.md#testing-break-glass-twice-a-year).
