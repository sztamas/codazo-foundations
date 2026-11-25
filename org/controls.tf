# Optional Control Tower controls, enabled on every OU (management is not in an
# OU, and controls never apply to it). The mandatory controls and region deny
# come with the landing zone and baselines and are not managed here.
#
# Each control is keyed by its alias (what the console and docs show) and points
# to its Control Catalog ID. The ID is AWS's stable, global identifier for the
# control: the same in every account and region. The API only accepts the
# catalog ARN, and the provider has no data source to look an alias up, so the
# IDs are written out. To check or find one:
#
#   aws controlcatalog list-controls --region eu-central-1 \
#     --query "Controls[?contains(Aliases, 'CT.S3.PV.5')].[Arn,Name]" --output text
#
# Proactive controls are left out: they are CloudFormation hooks and never see
# Terraform changes.
#
# Deliberately skipped:
#   AWS-GR_RESTRICT_ROOT_USER        would deny everything in AssumeRoot sessions, the only root access
#   AWS-GR_ROOT_ACCOUNT_MFA_ENABLED  members have no root password, so it only reports noise
#   CT.S3.PV.2                       allows header auth only, which breaks presigned URLs
#   CT.S3.PV.3                       requires TLS 1.3, which some clients can't do

locals {
  controls = {
    # ---- Preventive, SCP: the action is denied ----

    # Disallow creation of access keys for the root user.
    # Backstop to centralized root access: even a recovered root can't get keys.
    "AWS-GR_RESTRICT_ROOT_USER_ACCESS_KEYS" = "8ui9y3oace2513xarz8aqojl7"

    # Disallow sharing an EBS snapshot with all AWS accounts
    # (ModifySnapshotAttribute with group "all" is denied).
    "CT.EC2.PV.3" = "chlzfpsllhs3knp1ixr773wa6"

    # ---- Preventive, declarative policy: an account setting is enforced ----

    # Turn on EBS snapshot block public access in every account. Snapshots that
    # were public before are treated as private.
    "CT.EC2.PV.7" = "ek6wc2bmgzmho1kk6bn236mqt"

    # Turn on AMI block public access in every account. No new public AMIs;
    # AMIs that were already public stay public.
    "CT.EC2.PV.11" = "clmlaa2in1wkntwekh7uw2jyx"

    # ---- Preventive, resource control policy: applies to the org's S3 resources
    # whoever calls them ----

    # Only principals inside the organization, or AWS service principals
    # (CloudFront OAC, log delivery), can call S3 APIs on our buckets.
    "CT.S3.PV.4" = "7oo9e9bcs8ilm6ekoxu322yb3"

    # S3 requests without TLS are denied (aws:SecureTransport = false).
    "CT.S3.PV.5" = "7mo7a2h2ebsq71l8k6uzr96ou"

    # ---- Detective, AWS Config rules: flagged as non-compliant, not blocked ----

    # Flag S3 buckets that allow public read through the bucket policy or ACLs.
    "AWS-GR_S3_BUCKET_PUBLIC_READ_PROHIBITED" = "8sw3pbid15t9cbww8d2w2qwgf"

    # Flag S3 buckets that allow public write.
    "AWS-GR_S3_BUCKET_PUBLIC_WRITE_PROHIBITED" = "9j9nwxj789d82sypnukhyyowy"

    # Flag security groups that allow SSH (22) from 0.0.0.0/0.
    "AWS-GR_RESTRICTED_SSH" = "6rilu41n0gb9w6mxrkyewoer4"

    # Flag security groups that allow TCP from 0.0.0.0/0 or ::/0 to common ports:
    # 20 and 21 (FTP), 3389 (RDP), 3306 and 4333 (MySQL), Control Tower's defaults.
    "AWS-GR_RESTRICTED_COMMON_PORTS" = "df2ta5ytg2zatj1q7y5e09u32"

    # Flag EBS volumes attached to EC2 instances that aren't encrypted.
    "AWS-GR_ENCRYPTED_VOLUMES" = "503uicglhjkokaajywfpt6ros"
  }

  control_ous = {
    security  = aws_organizations_organizational_unit.security.arn
    workloads = aws_organizations_organizational_unit.workloads.arn
    personal  = aws_organizations_organizational_unit.personal.arn
    sandbox   = aws_organizations_organizational_unit.sandbox.arn
  }

  # "<ou>/<alias>" => { ou_arn, control_id }
  control_targets = merge([
    for ou, ou_arn in local.control_ous : {
      for alias, id in local.controls : "${ou}/${alias}" => {
        ou_arn     = ou_arn
        control_id = id
      }
    }
  ]...)
}

resource "aws_controltower_control" "this" {
  for_each = local.control_targets

  control_identifier = "arn:aws:controlcatalog:::control/${each.value.control_id}"
  target_identifier  = each.value.ou_arn

  # The RCP and declarative-policy controls need those policy types enabled,
  # and the OUs must be registered before controls can go on them.
  depends_on = [
    aws_organizations_organization.this,
    aws_controltower_baseline.ou,
  ]
}
