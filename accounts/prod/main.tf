# codazo-prod: production, for workloads that made it through UAT. No workloads yet;
# for now this folder holds only the account baseline.

module "baseline" {
  source = "../../modules/account-baseline"
}
