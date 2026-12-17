# Retained AWS infrastructure

This Terraform state retains the existing private RDS PostgreSQL instance, original Secrets Manager secrets, networking required by the database and the single EC2 host, and the CloudFront HTTPS entry point.

The previous ECS/Fargate, ALB, NAT Gateway and migration EC2 configuration has been retired. Do not restore old configuration files and apply them without reviewing the plan; doing so would recreate those billable services.

For EC2 provisioning and CI/CD, use [the single-host deployment guide](../single-host/terraform/README.md). Keep both states separate: the retained state owns the database and secrets; the single-host state references their identifiers and never imports or replaces them.

Always inspect `terraform plan` before apply. Database and secret changes must be reviewed explicitly. Their existing values must not be copied into Terraform variable files or state. The RDS master password is retrieved from its managed Secrets Manager secret at deployment time.

CloudFront forwards all paths to the EC2 Nginx origin using the AWS hostname. Caching is disabled for the application entry point to prevent caching authenticated API responses. EC2 HTTP ingress is restricted to the CloudFront origin-facing managed prefix list. The Nginx CloudFront configuration supplies the viewer HTTPS scheme and uses the CloudFront viewer address for rate limits where available.

The old static bucket, image repository and managed Redis cluster have been removed. Redis now runs on the EC2 instance with AOF persistence. The database and original secrets remain active. The old broker and its pending messages were deleted with explicit operator authorization; no messages were archived or replayed.
