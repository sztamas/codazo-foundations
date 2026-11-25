# codazo-foundations

Terraform for the AWS Organization of Codazo Tech, a one-person company: a
Control Tower landing zone with the multi-account layout AWS recommends, cut down
to the essentials. It is built to be safe to run alone, to cost next to nothing
at low spend, and to grow by adding accounts.

- **Everything in Terraform.** Control Tower launched the landing zone; it and
  every resource that existed before were imported, so the code describes what
  is live. The one exception, region deny, is a landing zone setting, recorded
  in [decisions.md](docs/decisions.md#two-regions).
- **No long-lived credentials on the laptop.** The CLI uses short-lived
  Identity Center sessions, read-only by default, instead of access keys in
  `~/.aws/credentials`; no IAM users except break-glass; no root credentials in
  member accounts; passkeys instead of authenticator codes.
- **Essential guardrails only:** two regions, org-only and TLS-only S3, no
  public snapshots or AMIs, no IAM users in member accounts, alerts on what
  should never happen, and budgets sized to actual spend.
- **A read-only identity for the AI coding agent** that works in the repo: it
  can plan, but never apply.

> **A reference, not a module.** This is the live setup of one small company,
> shared to show how it's done. It won't apply to your organization as is:
> names, regions, accounts and guardrails are mine, and some resources were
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
| Security | log-archive | Control Tower's CloudTrail and Config logs |
| Security | audit | Control Tower's security tooling and Config aggregation |
| Workloads | codazo-prod | Production (the tamas-szabo.com site, planned) |
| Workloads | codazo-uat | Staging |
| Sandbox | codazo-sandbox | Playground |
| Personal | tamas-szabo-personal | Personal files, kept apart from company access |

This is AWS's recommended OU layout, trimmed to what one person needs. Adding an
account or an OU later is a few lines of Terraform.

A Personal OU arguably has no place in a company organization, but my personal
files lived in the old accounts too; an account of their own keeps them apart
from company access and guardrails.

## How it works

### Landing zone and guardrails

Control Tower provides the org-wide CloudTrail, AWS Config and the log-archive
and audit accounts. On top of that I added a small set of guardrails that stop
the expensive or unrecoverable mistakes: only two regions allowed
(eu-central-1, and us-east-1 for global services), no public EBS snapshots or
AMIs, S3 reachable only over TLS and only from inside the organization, and no
IAM users or access keys in member accounts. Detective controls flag public
buckets, open SSH and similar ports, and unencrypted volumes. It is deliberately
not a compliance programme: everything else would be noise for a one-person
org. [`org/`](org/)

### Access

People sign in through IAM Identity Center only, with permissions assigned to
groups, never to users. Read-only is the default everywhere; admin is a
separate, short-lived session I pick on purpose, so a plan can never change
anything. Nothing long-lived sits on the laptop: the CLI gets short-lived
sessions from Identity Center, where access keys used to be. Member accounts
have no root credentials at all (centralized root access), and the only IAM user
is a break-glass user for when Identity Center itself is broken. Every identity
that matters is protected by passkeys, a YubiKey plus two device passkeys,
instead of authenticator-app codes. [`identity/`](identity/)

### Alerts and cost

Sign-in alerts fire only on what should never happen: a root or break-glass
sign-in. With one admin, alerting on admin sessions would just train me to
ignore the emails. A separate alert reports any region being enabled or disabled
from the management account, since only two regions are meant to be in use.
Budgets are sized to actual spend, a few dollars per account, and cost anomaly
detection is set low enough to catch a mistake within a day.
[`billing/`](billing/)

### Terraform layout and state

The code is split into small roots by how often they change: the state bucket,
the landing zone, the organization, identity, billing, and one folder per member
account that holds resources. Each has its own state, so a plan stays fast and a
mistake stays contained. State uses S3-native locking, and member-account folders
can reach only their own state key. Every provider refuses to run against the
wrong account, tags what it creates with the repo and folder, and irreplaceable
resources can't be destroyed by accident.

Publishing was planned from the start: no account IDs or email addresses are in
git, pre-commit hooks enforce it, and the real values are backed up outside the
repo with a script that can check the backup is current.

### Working with an AI agent

Claude Code runs as its own Identity Center user, which is only in the read-only
group and has no admin profile it could name. It works inside the Claude Code
sandbox, which can read only that user's credentials. That lets it work and
plan, but it can't apply: every apply, and the review of its changes before one,
is done by me. The known compromise is that it can read Terraform state, which
includes account IDs and emails; a plan needs state, and nothing secret is in
it.

## Read more

- [docs/decisions.md](docs/decisions.md): each decision, why, and what was
  considered instead.
- [docs/operations.md](docs/operations.md): how to run it day to day, add an
  account, back up the tfvars and test break-glass.

Built with Terraform `~> 1.11`, AWS provider 6.x and Control Tower landing zone
4.0. The step-by-step build plan is kept separately, in the private
`codazo-notes` repo (`aws-organization-plan.md`).
