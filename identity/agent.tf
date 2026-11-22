# An Identity Center user for AI agents (Claude Code), in the ReadOnly group only. It runs on
# its own sso-session and its own AWS config file (~/.aws/config-agent), which has no admin
# profiles, so an agent can't reach an admin role by naming a profile. It inherits ReadOnly's
# limits too: no S3 object reads in data accounts, writes only to Terraform lock files.
# Never add it to Admins, Billing or a Control Tower group.

resource "aws_identitystore_user" "agent" {
  identity_store_id = local.identity_store_id

  user_name    = "agent"
  display_name = "Claude Code agent"

  name {
    given_name  = "Claude Code"
    family_name = "Agent"
  }

  emails {
    value   = var.agent_email
    primary = true
  }
}

resource "aws_identitystore_group_membership" "agent" {
  identity_store_id = local.identity_store_id
  group_id          = module.read_only.group_id
  member_id         = aws_identitystore_user.agent.user_id
}
