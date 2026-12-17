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
variable "database_name" {
  type    = string
  default = "galley_ops"
}
variable "database_username" {
  type    = string
  default = "galley_admin"
}
variable "single_host_origin_hostname" {
  type        = string
  description = "Public EC2 DNS origin behind the existing HTTPS distribution."
}
