# codazo-foundations

Terraform for the AWS Organization of Codazo Tech, a one-person company: a
Control Tower landing zone with the multi-account layout AWS recommends, cut down
to the essentials. It has to be safe for one person to run and cost next to
nothing while spend is low. It grows by adding accounts.

- **Everything in Terraform, almost.** Control Tower launched the landing zone,
  and it was imported along with everything that existed before, so the code
  describes what is live. A few settings stay outside it: region deny, my own
  Identity Center user and the MFA settings
  ([decisions.md](docs/decisions.md#console-launch-then-import-into-terraform)).
- **No long-lived credentials on the laptop.** The CLI gets short-lived Identity
  Center sessions, read-only unless I ask for admin. The only IAM user is
  break-glass, member accounts have no root credentials, and sign-ins use
  passkeys rather than authenticator codes.
- **Essential guardrails only:** two regions, org-only and TLS-only S3, no
  public snapshots or AMIs, no IAM users in workload, sandbox and personal
  accounts, alerts on what should never happen, and budgets sized to actual
  spend.
- **A read-only identity for the AI coding agent** that works in the repo: it
  can plan, but never apply.

> **Use it as a reference.** This is the live setup of one small company,
> published so you can see how it's done. It won't apply to your organization as
> is: names, regions, accounts and guardrails are mine, and some resources were
> imported rather than created. Read it, take what fits, and plan before you
> apply anything. MIT licensed ([LICENSE](LICENSE)), with no warranty.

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
|---|---|---|
| (root) | codazo-management | Organization, Control Tower, Identity Center, billing. Runs no workloads. |
| Security | log-archive | Control Tower's CloudTrail logs |
| Security | audit | Control Tower's security tooling, Config aggregation and Config logs |
| Workloads | codazo-prod | Production (the tamas-szabo.com site, planned) |
| Workloads | codazo-uat | Staging |
| Sandbox | codazo-sandbox | Playground |
| Personal | tamas-szabo-personal | Personal files, in an account of their own |

This is AWS's recommended OU layout, trimmed to what one person needs. Adding an
account or an OU later is a few lines of Terraform.

A Personal OU arguably has no place in a company organization, but my personal
files lived in the old accounts too. An account of their own keeps them out of
the company accounts' blast radius, and read-only sessions, the agent's
included, can list them but not download them.

## How it works

### Landing zone and guardrails

Control Tower provides the org-wide CloudTrail, AWS Config and the log-archive
and audit accounts. On top of that I added a small set of guardrails that stop
the expensive or unrecoverable mistakes: only two regions allowed
(eu-central-1, and us-east-1 for global services), no public EBS snapshots or
AMIs, S3 reachable only over TLS and only from inside the organization, and no
IAM users or access keys in workload, sandbox and personal accounts. Detective
controls flag public buckets, open SSH and similar ports, and unencrypted
volumes. This isn't a compliance programme. For a one-person org, the rest of
the catalogue would be noise. [`org/`](org/)

### Access

People sign in through IAM Identity Center only, with permissions assigned to
groups, never to users. Read-only is the default everywhere; admin is a
separate, short-lived session I pick on purpose, so the default credentials
can't change anything. Member accounts have no root credentials at all
(centralized root access), and the only IAM user is a break-glass user for when
Identity Center itself is broken. Every identity that matters is protected by
passkeys, a YubiKey plus two device passkeys. [`identity/`](identity/)

### Alerts and cost

Sign-in alerts fire only on what should never happen: a root or break-glass
sign-in. With one admin, alerting on admin sessions would just train me to
ignore the emails. A separate alert reports any region being enabled or disabled
from the management account, since only two regions are meant to be in use.
Budgets are sized to actual spend, a few dollars per account, and update up to
three times a day, so they are what catches a mistake first. Cost anomaly
detection, set to fire at a few dollars, is a slower second net.
[`billing/`](billing/)

### Terraform layout and state

The code is split into small roots by how often they change: the state bucket,
the landing zone, the organization, identity, billing, and one folder per member
account that holds resources. Each has its own state, so a plan stays fast and a
mistake stays contained. State uses S3-native locking, and member-account folders
can reach only their own state key. Every provider refuses to run against the
wrong account and tags what it creates with its repo and folder. Anything
irreplaceable has `prevent_destroy`.

I meant to publish this from the start, so no account IDs or email addresses are
in git, and a pre-commit hook keeps it that way. The real values are backed up
outside the repo, and a script checks the backup is current.

### Working with an AI agent

All this work is done in collaboration with Claude Code: Claude writes most of
the code, but it is directed and reviewed by me.

To avoid any surprises, Claude isn't expected to ever run terraform applies.
That is left to me, so I review and understand each change.

This doesn't rely just on instructions for Claude to behave: Claude runs as its
own ReadOnly Identity Center user. It has no access to any admin profiles, and
it runs in a sandbox that stops it reaching files that would give it more rights
than the ReadOnly profile allows.

It can read state. That's a compromise worth taking: state has no real secrets
and should never have them, and being able to run terraform plan has real
benefits.

## Read more

- [docs/decisions.md](docs/decisions.md): each decision, why, and what was
  considered instead.
- [docs/operations.md](docs/operations.md): how to run it day to day, add an
  account, back up the tfvars and test break-glass.

Built with Terraform `~> 1.11`, AWS provider 6.x and Control Tower landing zone
4.0. My step-by-step build plan is in a private repo, so it isn't linked here.
