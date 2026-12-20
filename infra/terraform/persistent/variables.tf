variable "domain" {
  type    = string
  default = "mehewara.bimsarawijewantha.com"
}

variable "github_repo" {
  type    = string
  default = "HarshaJayaweera21/Mehewara"
}

# Set in persistent.auto.tfvars (gitignored), never committed.
variable "budget_email" {
  type = string
}
