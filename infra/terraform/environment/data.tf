data "terraform_remote_state" "persistent" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "persistent/terraform.tfstate"
    region = "ap-south-1"
  }
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  persistent = data.terraform_remote_state.persistent.outputs
  azs        = slice(data.aws_availability_zones.available.names, 0, 2)
  ssm_arn    = "arn:aws:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter/mehewara"
}
