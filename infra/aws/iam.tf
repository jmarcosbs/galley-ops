data "aws_iam_policy_document" "ecs_task_execution_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.aws_account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:*"]
    }
  }
}

resource "aws_iam_role" "ecs_task_execution" {
  name               = "${var.resource_prefix}-ecs-task-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_execution_trust.json

  tags = {
    Name = "${var.resource_prefix}-ecs-task-execution"
  }
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role" "ecs_task" {
  name               = "${var.resource_prefix}-ecs-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_execution_trust.json
  tags               = { Name = "${var.resource_prefix}-ecs-task" }
}

data "aws_iam_policy_document" "ecs_ai_runtime" {
  statement {
    actions   = ["transcribe:StartStreamTranscription"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "ecs_ai_runtime" {
  name   = "${var.resource_prefix}-ecs-ai-runtime"
  role   = aws_iam_role.ecs_task.id
  policy = data.aws_iam_policy_document.ecs_ai_runtime.json
}

data "aws_iam_policy_document" "ecs_rds_secret" {
  statement {
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_db_instance.main.master_user_secret[0].secret_arn
    ]
  }
}

resource "aws_iam_role_policy" "ecs_rds_secret" {
  name   = "${var.resource_prefix}-ecs-rds-secret"
  role   = aws_iam_role.ecs_task_execution.id
  policy = data.aws_iam_policy_document.ecs_rds_secret.json
}

data "aws_iam_policy_document" "ecs_django_secret_key" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.django_secret_key.arn]
  }
}

resource "aws_iam_role_policy" "ecs_django_secret_key" {
  name   = "${var.resource_prefix}-ecs-django-secret-key"
  role   = aws_iam_role.ecs_task_execution.id
  policy = data.aws_iam_policy_document.ecs_django_secret_key.json
}
data "aws_iam_policy_document" "ecs_telegram_secrets" {
  statement {
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.telegram_token.arn,
      aws_secretsmanager_secret.openai_api_key.arn,
      aws_secretsmanager_secret.telegram_webhook.arn,
    ]
  }
}

resource "aws_iam_role_policy" "ecs_telegram_secrets" {
  name   = "${var.resource_prefix}-ecs-telegram-secrets"
  role   = aws_iam_role.ecs_task_execution.id
  policy = data.aws_iam_policy_document.ecs_telegram_secrets.json
}

data "aws_iam_policy_document" "ecs_tailscale_secret" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.tailscale_authkey.arn]
  }
}

resource "aws_iam_role_policy" "ecs_tailscale_secret" {
  name   = "${var.resource_prefix}-ecs-tailscale-secret"
  role   = aws_iam_role.ecs_task_execution.id
  policy = data.aws_iam_policy_document.ecs_tailscale_secret.json
}

data "aws_iam_policy_document" "ecs_nfce_pem_secrets" {
  statement {
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.nfce_certificate_pem.arn,
      aws_secretsmanager_secret.nfce_private_key_pem.arn,
      aws_secretsmanager_secret.nfce_fiscal_credentials.arn,
      aws_secretsmanager_secret.restaurant_runtime_config.arn,
    ]
  }
}

resource "aws_iam_role_policy" "ecs_nfce_pem_secrets" {
  name   = "${var.resource_prefix}-ecs-nfce-pem-secrets"
  role   = aws_iam_role.ecs_task_execution.id
  policy = data.aws_iam_policy_document.ecs_nfce_pem_secrets.json
}
