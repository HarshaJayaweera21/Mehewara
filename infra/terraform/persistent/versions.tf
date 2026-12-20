terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  # bucket is passed at init: terraform init -backend-config="bucket=mehewara-tfstate-<account_id>"
  backend "s3" {
    key          = "persistent/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "ap-south-1"
  default_tags {
    tags = { Project = "mehewara", ManagedBy = "terraform" }
  }
}

data "aws_caller_identity" "current" {}
