output "database_endpoint" { value = aws_db_instance.main.address }
output "database_secret_arn" { value = aws_db_instance.main.master_user_secret[0].secret_arn }
output "app_cloudfront_domain_name" { value = aws_cloudfront_distribution.app.domain_name }
output "app_cloudfront_distribution_id" { value = aws_cloudfront_distribution.app.id }

output "vpc_id" { value = aws_vpc.main.id }
output "public_subnet_id" { value = aws_subnet.public_a.id }
output "database_security_group_id" { value = aws_security_group.database.id }
