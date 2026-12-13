locals {
  ecs_image    = "${aws_ecr_repository.service.repository_url}:${var.service_image_tag}"
  service_host = var.use_aws_homologation_domain ? aws_cloudfront_distribution.app.domain_name : var.service_domain
  public_host  = var.use_aws_homologation_domain ? aws_cloudfront_distribution.app.domain_name : var.public_site_domain

  ecs_environment = [
    { name = "DEBUG", value = "false" },
    { name = "AWS_REGION", value = var.aws_region },
    { name = "OPENAI_MODEL", value = var.openai_model },
    { name = "SERVICE_DOMAIN", value = local.service_host },
    { name = "PUBLIC_SITE_DOMAIN", value = local.public_host },
    { name = "DJANGO_ALLOWED_HOSTS", value = "${local.service_host},${aws_lb.main.dns_name}" },
    { name = "DJANGO_CSRF_TRUSTED_ORIGINS", value = join(",", concat(distinct(["https://${local.service_host}", "https://${local.public_host}"]), var.allow_http_testing ? ["http://${aws_lb.main.dns_name}"] : [])) },
    { name = "DJANGO_CORS_ALLOWED_ORIGINS", value = join(",", concat(distinct(["https://${local.service_host}", "https://${local.public_host}"]), var.allow_http_testing ? ["http://${aws_lb.main.dns_name}"] : [])) },
    { name = "POSTGRES_DB", value = aws_db_instance.main.db_name },
    { name = "POSTGRES_USER", value = aws_db_instance.main.username },
    { name = "POSTGRES_HOST", value = aws_db_instance.main.address },
    { name = "POSTGRES_PORT", value = "5432" },
    { name = "REDIS_HOST", value = aws_elasticache_replication_group.main.primary_endpoint_address },
    { name = "REDIS_PORT", value = "6379" },
    { name = "REDIS_TLS", value = "true" },
  ]

  ecs_secrets = concat([
    { name = "DJANGO_SECRET_KEY", valueFrom = aws_secretsmanager_secret.django_secret_key.arn },
    { name = "POSTGRES_PASSWORD", valueFrom = "${aws_db_instance.main.master_user_secret[0].secret_arn}:password::" },
    { name = "TELEGRAM_TOKEN", valueFrom = aws_secretsmanager_secret.telegram_token.arn },
    { name = "OPENAI_API_KEY", valueFrom = aws_secretsmanager_secret.openai_api_key.arn },
    { name = "TELEGRAM_WEBHOOK_SECRET", valueFrom = aws_secretsmanager_secret.telegram_webhook.arn },
    { name = "PRINTER_SERVER_URL", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:PRINTER_SERVER_URL::" },
    { name = "NFCE_ENVIRONMENT", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:NFCE_ENVIRONMENT::" },
    { name = "KITCHEN_CHAT_ID", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:KITCHEN_CHAT_ID::" },
    { name = "GENERAL_CHAT_ID", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:GENERAL_CHAT_ID::" },
    { name = "RAZAO_SOCIAL_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:RAZAO_SOCIAL_EMITENTE::" },
    { name = "NOME_FANTASIA_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:NOME_FANTASIA_EMITENTE::" },
    { name = "CNPJ_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:CNPJ_EMITENTE::" },
    { name = "INSCRICAO_ESTADUAL_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:INSCRICAO_ESTADUAL_EMITENTE::" },
    { name = "CODIGO_DE_REGIME_TRIBUTARIO_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:CODIGO_DE_REGIME_TRIBUTARIO_EMITENTE::" },
    { name = "CERTIFICATE_UF", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:CERTIFICATE_UF::" },
    { name = "SERIE_NF_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:SERIE_NF_EMITENTE::" },
    { name = "ENDERECO_LOGRADOURO_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:ENDERECO_LOGRADOURO_EMITENTE::" },
    { name = "ENDERECO_NUMERO_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:ENDERECO_NUMERO_EMITENTE::" },
    { name = "ENDERECO_BAIRRO_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:ENDERECO_BAIRRO_EMITENTE::" },
    { name = "ENDERECO_MUNICIPIO_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:ENDERECO_MUNICIPIO_EMITENTE::" },
    { name = "ENDERECO_UF_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:ENDERECO_UF_EMITENTE::" },
    { name = "ENDERECO_CEP_EMITENTE", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:ENDERECO_CEP_EMITENTE::" },
    { name = "CNPJ_RESPONSAVEL_TECNICO", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:CNPJ_RESPONSAVEL_TECNICO::" },
    { name = "CONTATO_RESPONSAVEL_TECNICO", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:CONTATO_RESPONSAVEL_TECNICO::" },
    { name = "EMAIL_RESPONSAVEL_TECNICO", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:EMAIL_RESPONSAVEL_TECNICO::" },
    { name = "FONE_RESPONSAVEL_TECNICO", valueFrom = "${aws_secretsmanager_secret.restaurant_runtime_config.arn}:FONE_RESPONSAVEL_TECNICO::" },
    ], var.enable_nfce_pem ? [
    { name = "NFCE_CERTIFICATE_PEM", valueFrom = aws_secretsmanager_secret.nfce_certificate_pem.arn },
    { name = "NFCE_PRIVATE_KEY_PEM", valueFrom = aws_secretsmanager_secret.nfce_private_key_pem.arn },
    { name = "TOKEN_HOMOLOGACAO", valueFrom = "${aws_secretsmanager_secret.nfce_fiscal_credentials.arn}:token_homologacao::" },
    { name = "CSC_HOMOLOGACAO", valueFrom = "${aws_secretsmanager_secret.nfce_fiscal_credentials.arn}:csc_homologacao::" },
  ] : [])

  worker_queues = {
    default       = { cpu = "512", memory = "1024", concurrency = "2", queues = "default", tailscale = false }
    notifications = { cpu = "256", memory = "512", concurrency = "1", queues = "notifications", tailscale = false }
    printing      = { cpu = "512", memory = "1024", concurrency = "3", queues = "kitchen,bar,printing", tailscale = true }
  }
}

resource "aws_ecs_task_definition" "asgi" {
  family                   = "${var.resource_prefix}-asgi"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([{
    name         = "asgi"
    image        = local.ecs_image
    essential    = true
    command      = ["daphne", "--proxy-headers", "-b", "0.0.0.0", "-p", "8000", "core.asgi:application"]
    portMappings = [{ containerPort = 8000, protocol = "tcp" }]
    environment  = local.ecs_environment
    secrets      = local.ecs_secrets
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "asgi"
      }
    }
  }])

  tags = { Name = "${var.resource_prefix}-asgi" }
}

resource "aws_ecs_task_definition" "worker" {
  for_each                 = local.worker_queues
  family                   = "${var.resource_prefix}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = each.value.cpu
  memory                   = each.value.memory
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode(concat([{
    name      = each.key
    image     = local.ecs_image
    essential = true
    command = [
      "celery", "-A", "core", "worker", "--loglevel=info",
      "--concurrency=${each.value.concurrency}", "--queues=${each.value.queues}"
    ]
    environment = concat(local.ecs_environment, each.value.tailscale ? [{ name = "HTTP_PROXY", value = "http://127.0.0.1:1055" }] : [])
    secrets     = local.ecs_secrets
    dependsOn   = each.value.tailscale ? [{ containerName = "tailscale", condition = "START" }] : []
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = each.key
      }
    }
    }], each.value.tailscale ? [{
    name      = "tailscale"
    image     = "tailscale/tailscale:stable"
    essential = true
    environment = [
      { name = "TS_USERSPACE", value = "true" },
      { name = "TS_STATE_DIR", value = "/tmp/tailscale" },
      { name = "TS_OUTBOUND_HTTP_PROXY_LISTEN", value = "127.0.0.1:1055" },
    ]
    secrets = [{ name = "TS_AUTHKEY", valueFrom = aws_secretsmanager_secret.tailscale_authkey.arn }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "tailscale-${each.key}"
      }
    }
  }] : []))

  tags = { Name = "${var.resource_prefix}-${each.key}" }
}

resource "aws_ecs_service" "web" {
  name                              = "${var.resource_prefix}-web"
  cluster                           = aws_ecs_cluster.main.id
  task_definition                   = aws_ecs_task_definition.web.arn
  desired_count                     = var.run_services ? 1 : 0
  launch_type                       = "FARGATE"
  platform_version                  = "LATEST"
  health_check_grace_period_seconds = 120

  network_configuration {
    subnets          = [aws_subnet.private_app_a.id, aws_subnet.private_app_b.id]
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.web.arn
    container_name   = "web"
    container_port   = 8000
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  lifecycle {
    precondition {
      condition     = !var.run_services || var.validated_certificate_arn != "" || var.allow_http_testing
      error_message = "Valide o certificado ACM ou habilite allow_http_testing para um teste temporario sem DNS."
    }
  }

  depends_on = [aws_lb_listener.http, aws_iam_role_policy.ecs_rds_secret, aws_iam_role_policy.ecs_django_secret_key, aws_iam_role_policy.ecs_telegram_secrets, aws_iam_role_policy.ecs_tailscale_secret, aws_iam_role_policy.ecs_nfce_pem_secrets, aws_iam_role_policy.ecs_ai_runtime]
}

resource "aws_ecs_service" "asgi" {
  name                              = "${var.resource_prefix}-asgi"
  cluster                           = aws_ecs_cluster.main.id
  task_definition                   = aws_ecs_task_definition.asgi.arn
  desired_count                     = var.run_services ? 1 : 0
  launch_type                       = "FARGATE"
  platform_version                  = "LATEST"
  health_check_grace_period_seconds = 120

  network_configuration {
    subnets          = [aws_subnet.private_app_a.id, aws_subnet.private_app_b.id]
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.asgi.arn
    container_name   = "asgi"
    container_port   = 8000
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  depends_on = [aws_lb_listener_rule.websocket_http, aws_lb_listener_rule.websocket_https, aws_iam_role_policy.ecs_rds_secret, aws_iam_role_policy.ecs_django_secret_key, aws_iam_role_policy.ecs_telegram_secrets, aws_iam_role_policy.ecs_tailscale_secret, aws_iam_role_policy.ecs_nfce_pem_secrets, aws_iam_role_policy.ecs_ai_runtime]
}

resource "aws_ecs_service" "worker" {
  for_each         = local.worker_queues
  name             = "${var.resource_prefix}-${each.key}"
  cluster          = aws_ecs_cluster.main.id
  task_definition  = aws_ecs_task_definition.worker[each.key].arn
  desired_count    = var.run_services && (!each.value.tailscale || var.run_print_workers) ? 1 : 0
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = [aws_subnet.private_app_a.id, aws_subnet.private_app_b.id]
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  depends_on = [aws_iam_role_policy.ecs_rds_secret, aws_iam_role_policy.ecs_django_secret_key, aws_iam_role_policy.ecs_telegram_secrets, aws_iam_role_policy.ecs_tailscale_secret, aws_iam_role_policy.ecs_nfce_pem_secrets, aws_iam_role_policy.ecs_ai_runtime]
}
