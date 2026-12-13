resource "aws_secretsmanager_secret" "django_secret_key" {
  name        = "${var.resource_prefix}-django-secret-key"
  description = "Chave secreta do Django em producao"

  tags = {
    Name = "${var.resource_prefix}-django-secret-key"
  }
}
resource "aws_secretsmanager_secret" "telegram_token" {
  name        = "${var.resource_prefix}-telegram-token"
  description = "Token do bot Telegram"
  tags        = { Name = "${var.resource_prefix}-telegram-token" }
}

resource "aws_secretsmanager_secret" "telegram_webhook" {
  name        = "${var.resource_prefix}-telegram-webhook-secret"
  description = "Segredo de verificacao do webhook Telegram"
  tags        = { Name = "${var.resource_prefix}-telegram-webhook-secret" }
}

resource "aws_secretsmanager_secret" "tailscale_authkey" {
  name        = "${var.resource_prefix}-tailscale-authkey"
  description = "Chave reutilizavel e efemera para os workers de impressao entrarem na tailnet"
  tags        = { Name = "${var.resource_prefix}-tailscale-authkey" }
}

resource "aws_secretsmanager_secret" "nfce_certificate_pem" {
  name        = "${var.resource_prefix}-nfce-certificate-pem"
  description = "Certificado publico PEM da NFC-e; valor cadastrado fora do Terraform"
  tags        = { Name = "${var.resource_prefix}-nfce-certificate-pem" }
}

resource "aws_secretsmanager_secret" "nfce_private_key_pem" {
  name        = "${var.resource_prefix}-nfce-private-key-pem"
  description = "Chave privada PEM da NFC-e; valor cadastrado fora do Terraform"
  tags        = { Name = "${var.resource_prefix}-nfce-private-key-pem" }
}

resource "aws_secretsmanager_secret" "nfce_fiscal_credentials" {
  name        = "${var.resource_prefix}-nfce-fiscal-credentials"
  description = "JSON com token_producao e csc_producao da NFC-e; valor cadastrado fora do Terraform"
  tags        = { Name = "${var.resource_prefix}-nfce-fiscal-credentials" }
}

resource "aws_secretsmanager_secret" "restaurant_runtime_config" {
  name        = "${var.resource_prefix}-restaurant-runtime-config"
  description = "Configuracoes especificas do restaurante entregues aos containers ECS"
  tags        = { Name = "${var.resource_prefix}-restaurant-runtime-config" }
}

resource "aws_secretsmanager_secret" "openai_api_key" {
  name        = "${var.resource_prefix}-openai-api-key"
  description = "Chave da API OpenAI; valor cadastrado fora do Terraform"
  tags        = { Name = "${var.resource_prefix}-openai-api-key" }
}
