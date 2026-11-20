# Email on every console sign-in (successful or not) by root or the break-glass user,
# and on any region being enabled or disabled, from any enabled region.

module "signin_alert" {
  source = "../modules/signin-alert"

  email      = var.alert_email
  user_names = [aws_iam_user.break_glass.name]
}
