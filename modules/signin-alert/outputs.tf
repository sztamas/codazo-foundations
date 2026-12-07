output "topic_arn" {
  description = "The alert topic, already subscribed to the alert email and phone numbers; other notifications can publish to it."
  value       = aws_sns_topic.this.arn
}
