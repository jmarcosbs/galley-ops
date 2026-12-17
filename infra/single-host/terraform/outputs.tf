output "instance_id" { value = aws_instance.host.id }
output "public_ip" { value = aws_eip.host.public_ip }
output "runtime_secret_arn" { value = aws_secretsmanager_secret.runtime.arn }
output "backup_bucket" { value = aws_s3_bucket.files["backups"].id }
output "release_bucket" { value = aws_s3_bucket.files["releases"].id }
output "service_repository" { value = aws_ecr_repository.images["service"].repository_url }
output "frontend_repository" { value = aws_ecr_repository.images["frontend"].repository_url }
output "github_deploy_role_arn" { value = aws_iam_role.deploy.arn }

output "origin_hostname" { value = aws_eip.host.public_dns }
