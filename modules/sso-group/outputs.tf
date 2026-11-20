output "group_id" {
  value = aws_identitystore_group.this.group_id
}

output "permission_set_arn" {
  value = aws_ssoadmin_permission_set.this.arn
}
