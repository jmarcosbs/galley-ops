output "alb_dns_name" {
  value = aws_lb.main.dns_name
}

output "service_certificate_arn" {
  value = one(aws_acm_certificate.service[*].arn)
}

output "service_certificate_dns_validation" {
  value = flatten([for certificate in aws_acm_certificate.service : [for item in certificate.domain_validation_options : {
    name  = item.resource_record_name
    type  = item.resource_record_type
    value = item.resource_record_value
  }]])
}

output "web_target_group_arn" {
  value = aws_lb_target_group.web.arn
}

output "app_bucket_name" {
  description = "Bucket privado que recebe o conteudo de app/out."
  value       = aws_s3_bucket.app.bucket
}

output "app_cloudfront_domain_name" {
  description = "Endereco HTTPS temporario do front, sem configurar DNS personalizado."
  value       = aws_cloudfront_distribution.app.domain_name
}

output "app_cloudfront_distribution_id" {
  description = "ID usado para invalidar o cache depois de publicar o front."
  value       = aws_cloudfront_distribution.app.id
}
