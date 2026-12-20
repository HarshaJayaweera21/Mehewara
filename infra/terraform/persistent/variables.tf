variable "domain" {
  type    = string
  default = "mehewara.bimsarawijewantha.com"
}

# GitHub's OIDC "sub" prefix for this repo. It uses the immutable format (owner and repo ids);
# check with: gh api repos/HarshaJayaweera21/Mehewara/actions/oidc/customization/sub
variable "github_sub_prefix" {
  type    = string
  default = "repo:HarshaJayaweera21@167767055/Mehewara@1370292776"
}

# Set in persistent.auto.tfvars (gitignored), never committed.
variable "budget_email" {
  type = string
}
