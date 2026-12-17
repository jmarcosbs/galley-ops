variable "aws_region" {
  type    = string
  default = "us-east-2"
}
variable "aws_account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Use a 12-digit AWS project ID."
  }
}
variable "resource_prefix" {
  type    = string
  default = "galley-single-host"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,25}$", var.resource_prefix))
    error_message = "Use 3-26 lowercase letters, digits and hyphens."
  }
}
variable "availability_zone" { type = string }
variable "ami_id" {
  description = "Pin an Ubuntu 24.04 x86_64 AMI in the selected Region; do not follow a moving latest AMI."
  type        = string
}
variable "instance_type" {
  type    = string
  default = "t3a.medium"
  validation {
    condition     = can(regex("^t3a?[.]", var.instance_type))
    error_message = "This bootstrap is for x86 T3/T3a instances."
  }
}
variable "data_disk_gib" {
  type    = number
  default = 30
  validation {
    condition     = var.data_disk_gib >= 20
    error_message = "Use at least 20 GiB for Docker data."
  }
}
variable "github_repository" {
  description = "Exact OWNER/REPO for the root repository."
  type        = string
  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "Use OWNER/REPO."
  }
}
variable "github_environment" {
  type    = string
  default = "single-host"
}
variable "existing_github_oidc_arn" {
  description = "Reuse the existing GitHub OIDC provider if present."
  type        = string
  default     = ""
}
variable "ingress_cidrs" {
  description = "Who can access the web entry point. Restrict for isolated HTTP testing."
  type        = set(string)
  default     = ["0.0.0.0/0"]
}

variable "vpc_id" { type = string }
variable "public_subnet_id" { type = string }
variable "database_security_group_id" { type = string }
variable "application_secret_arns" {
  type    = list(string)
  default = []
}

variable "cloudfront_only" {
  description = "Allow CloudFront origin-facing traffic to the host."
  type        = bool
  default     = true
}

variable "frontend_secret_name" {
  description = "Secrets Manager secret containing public frontend branding settings."
  type        = string
  default     = "galley-ops-front-envs"
}
