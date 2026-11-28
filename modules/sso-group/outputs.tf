output "group_id" {
  description = "Identity Center group ID, for adding memberships outside the module."
  value       = aws_identitystore_group.this.group_id
}

output "permission_set_arn" {
  description = "ARN of the group's permission set."
  value       = aws_ssoadmin_permission_set.this.arn
}
