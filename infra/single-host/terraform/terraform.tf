terraform {
  required_version = ">= 1.17.0, < 2.0.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}
provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]
  default_tags {
    tags = { Project = var.resource_prefix, ManagedBy = "Terraform", Deployment = "single-host" }
  }
}
data "aws_partition" "current" {}
locals {
  account_arn     = "arn:${data.aws_partition.current.partition}"
  artifact_bucket = "${var.resource_prefix}-${var.aws_account_id}-${var.aws_region}-releases"
  backup_bucket   = "${var.resource_prefix}-${var.aws_account_id}-${var.aws_region}-backups"
}
