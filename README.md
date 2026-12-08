# codazo-foundations

Terraform for the AWS Organization of Codazo Tech, a small, one-person company
with ambitions. It's a Control Tower landing zone with the multi-account layout
AWS recommends, cut down to the essentials. It tries to balance safety,
pragmatism and low cost, while leaving room to grow without headaches.

The goal was to consolidate and clean up several older accounts into a proper
AWS multi-account Organization, and to improve the security posture along the
way.

- **Everything in Terraform (almost).** Control Tower launched the landing zone,
  and it was imported along with everything that existed before, so the code
  describes what is live. (A few settings stay outside it: region deny, my own
  Identity Center user and the MFA settings; see
  [decisions.md](docs/decisions.md#console-launch-then-import-into-terraform).)
- **Improved security posture.** No long-lived credentials on laptops, only
  short-lived Identity Center sessions, read-only unless I ask for admin. The
  only IAM user is break-glass, member accounts have no root credentials, and
  sign-ins use passkeys rather than authenticator codes. Alerts, by email and
  SMS, fire on root or break-glass sign-ins.
- **Essential guardrails only:** the few that stop expensive or unrecoverable
  mistakes, and budgets set to cheapskate levels.
- **A read-only identity for the AI coding agent** that works in the repo: it
  can plan, but never apply. Claude, I love the enthusiasm for tackling even the
  most boring tasks, but I've seen some of the things you do.

> **Use it as a reference.** This is the live setup of one small company,
> published as part of a larger learn-in-public effort. It's specific to Codazo
> and isn't meant to apply to your organization as is. Read it and take whatever
> fits.\
> MIT licensed ([LICENSE](LICENSE)), with no warranty.

## At a glance

```mermaid
flowchart TB
  root["Root: codazo-management"] --> sec[Security OU] & wl[Workloads OU] & sb[Sandbox OU] & pe[Personal OU]
  sec --> la[log-archive] & au[audit]
  wl --> prod[codazo-prod] & uat[codazo-uat]
  sb --> sbx[codazo-sandbox]
  pe --> per[tamas-szabo-personal]
```

| OU | Account | Purpose |
| --- | --- | --- |
| (root) | codazo-management | Organization, Control Tower, Identity Center, billing. Runs no workloads. |
| Security | log-archive | Control Tower's CloudTrail logs |
| Security | audit | Control Tower's security tooling, Config aggregation and Config logs |
| Workloads | codazo-prod | Production, for workloads that made it through UAT |
| Workloads | codazo-uat | Staging |
| Sandbox | codazo-sandbox | Playground, and the default account for day-to-day work |
| Personal | tamas-szabo-personal | Personal files, in an account of their own |

This is AWS's recommended OU layout, trimmed to what one person needs. Adding an
account or an OU later is a few lines of Terraform.

A Personal OU arguably has no place in a company organization, but let's embrace
the messiness of life over pristine plans. My personal files get an account of
their own, which keeps them out of the company accounts' blast radius but under
the same structure. Read-only sessions, Claude's included, can list them but not
download them.

## How it works

### Landing zone and guardrails

Control Tower provides the org-wide CloudTrail, AWS Config and the log-archive
and audit accounts. On top of that I added a small set of guardrails that stop
the expensive or unrecoverable mistakes, like resources in unexpected regions or
anything made public by accident. It isn't a compliance programme, just a
starting point: enabling another control later is a few lines of Terraform. The
full list, with why each one is there, is in
[`org/controls.tf`](org/controls.tf) and [`org/scps.tf`](org/scps.tf).

### Access

People sign in through IAM Identity Center only, with permissions assigned to
groups, never to users. Read-only is the default everywhere; admin is a
separate, short-lived session I pick on purpose, so the default credentials
can't change anything. Member accounts have no root credentials at all
(centralized root access), and the only IAM user is a [break-glass
user](https://tamas-szabo.com/posts/break-glass/) for when Identity Center itself
is broken. Every identity that matters is protected by
passkeys: a YubiKey plus a phone passkey. [`identity/`](identity/)

### Alerts and cost

Sign-in alerts, by email and SMS, fire only on what should never happen: a root or break-glass
sign-in. A separate alert reports any region being enabled or disabled from the
management account, since only two regions are meant to be in use, and another
any IAM user, access key or console password being created there, since
break-glass is meant to be the only IAM user. I keep alerts
to a minimum because I hate noise, and noisy alerts teach you to ignore them.
Budgets are sized to actual spend, a few dollars per account. Cost anomaly
detection is a second net. [`billing/`](billing/)

### Terraform layout and state

The code is split into small roots by how often they're expected to change.
Separate state per folder keeps plans and applies fast and limits the blast
radius. It isn't wired into CI/CD yet and assumes a single user, but state is in
S3 with S3-native locking. Providers refuse to run against the wrong account,
and member-account folders can reach only their own state key. Anything
irreplaceable has `prevent_destroy`.

Account IDs and email addresses aren't secrets as such, but I wouldn't want them
in a public repo. They stay in gitignored `.tfvars` files, backed up separately
with a script, and a pre-commit hook tries to keep it that way forever.

### Working with an AI agent

All this work is done in collaboration with Claude Code: Claude writes most of
the code, but it is directed and reviewed by me.

To avoid any surprises, Claude isn't expected to ever run terraform applies.
That is left to me, so I review and understand each change.

This doesn't rely just on instructions for Claude to behave: Claude runs as its
own ReadOnly Identity Center user. It has no access to any admin profiles, and
it runs in a sandbox that keeps it away from my credentials.

That setup is a precaution against shooting myself in the foot, not complete
security. A mistaken command from Claude can't change anything in AWS, but
Claude can still write code, scripts and hooks that I later run with my own
credentials, so my review of every change remains the real boundary. Tightening
the sandbox is an [open item](docs/decisions.md#open-items).

It can read state. That's a compromise worth taking: state has no real secrets
and should never have them, and being able to run terraform plan has real
benefits.

## Read more

- [docs/decisions.md](docs/decisions.md): each decision, why, and the
  alternatives that were considered.
- [docs/operations.md](docs/operations.md): how to run it day to day, add an
  account, back up the tfvars and test break-glass.
- [Break-glass access: don't get locked out of AWS](https://tamas-szabo.com/posts/break-glass/):
  a blog post on the principles behind break-glass access and how it's set up here.

Built with Terraform `~> 1.11`, AWS provider 6.x and Control Tower landing zone
4.0. My step-by-step build plan is in a private repo, so it isn't linked here.
