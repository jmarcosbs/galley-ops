variable "aws_region" {
  description = "Regiao AWS da instalacao."
  type        = string
}

variable "aws_account_id" {
  description = "ID do projeto/conta autorizado para o deploy."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "aws_account_id deve conter 12 digitos."
  }
}

variable "resource_prefix" {
  description = "Prefixo dos recursos; preservar o valor em instalacoes existentes."
  type        = string
  default     = "galley-ops"
}

variable "app_bucket_name" {
  description = "Nome globalmente unico do bucket do front."
  type        = string
}

variable "database_name" {
  type    = string
  default = "galley_ops"
}

variable "database_username" {
  type    = string
  default = "galley_admin"
}

variable "migration_ami_id" {
  description = "AMI da instancia temporaria de migracao na regiao escolhida."
  type        = string
}

variable "use_aws_homologation_domain" {
  description = "Usa o dominio padrao do CloudFront para front, API e WebSockets durante a homologacao."
  type        = bool
  default     = false
}

variable "request_service_certificate" {
  description = "Solicita certificado ACM para o dominio proprio somente na preparacao do corte."
  type        = bool
  default     = false
}

variable "service_domain" {
  type    = string
  default = "service.example.com"
}

variable "public_site_domain" {
  type    = string
  default = "example.com"
}

variable "validated_certificate_arn" {
  description = "ARN do certificado ACM depois da validacao DNS. Vazio usa HTTP temporariamente."
  type        = string
  default     = ""
}

variable "service_image_tag" {
  type    = string
  default = "aws-deploy-1"
}

variable "run_services" {
  description = "Inicia as tarefas ECS somente apos segredos, imagem e DNS estarem prontos."
  type        = bool
  default     = false
}

variable "openai_model" {
  type    = string
  default = "gpt-4.1-mini"
}

variable "allow_http_testing" {
  description = "Permite subir ECS para testes via DNS do ALB antes da validacao do certificado. Nao usar no corte final."
  type        = bool
  default     = false
}

variable "run_print_workers" {
  description = "Inicia o worker unico de impressao somente apos configurar a auth key Tailscale e testar o driver."
  type        = bool
  default     = false
}

variable "enable_nfce_pem" {
  description = "Injeta certificado, chave e credenciais fiscais apenas depois de cadastrar os tres segredos no Secrets Manager."
  type        = bool
  default     = false
}


variable "nfce_environment" {
  description = "Ambiente fiscal NFC-e: homologacao ou producao."
  type        = string
  default     = "homologacao"
  validation {
    condition     = contains(["homologacao", "producao"], var.nfce_environment)
    error_message = "nfce_environment deve ser homologacao ou producao."
  }
}
