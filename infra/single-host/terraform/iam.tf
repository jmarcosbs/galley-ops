resource "aws_iam_role" "host" {
  name = "${var.resource_prefix}-host"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "ec2.amazonaws.com" }
  }] })
}
resource "aws_iam_instance_profile" "host" {
  name = var.resource_prefix
  role = aws_iam_role.host.name
}
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.host.name
  policy_arn = "${local.account_arn}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
resource "aws_iam_role_policy" "host" {
  role = aws_iam_role.host.name
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = ["ecr:GetAuthorizationToken", "transcribe:StartStreamTranscription"], Resource = "*" },
    { Effect = "Allow", Action = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"], Resource = [for repo in aws_ecr_repository.images : repo.arn] },
    { Effect = "Allow", Action = "secretsmanager:GetSecretValue", Resource = concat([aws_secretsmanager_secret.runtime.arn], var.application_secret_arns) },
    { Effect = "Allow", Action = "s3:GetObject", Resource = "${aws_s3_bucket.files["releases"].arn}/releases/*" },
    { Effect = "Allow", Action = "s3:PutObject", Resource = ["${aws_s3_bucket.files["backups"].arn}/postgres/*", "${aws_s3_bucket.files["backups"].arn}/redis/*"] }
  ] })
}
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.existing_github_oidc_arn == "" ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}
locals {
  github_oidc_arn = var.existing_github_oidc_arn != "" ? var.existing_github_oidc_arn : aws_iam_openid_connect_provider.github[0].arn
}
resource "aws_iam_role" "deploy" {
  name = "${var.resource_prefix}-github-deploy"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Allow", Action = "sts:AssumeRoleWithWebIdentity"
    Principal = { Federated = local.github_oidc_arn }
    Condition = { StringEquals = {
      "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
      "token.actions.githubusercontent.com:sub" = "repo:${var.github_repository}:environment:${var.github_environment}"
    } }
  }] })
}
data "aws_secretsmanager_secret" "frontend" {
  name = var.frontend_secret_name
}

resource "aws_iam_role_policy" "deploy" {
  role = aws_iam_role.deploy.name
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" },
    { Effect = "Allow", Action = "secretsmanager:GetSecretValue", Resource = data.aws_secretsmanager_secret.frontend.arn },
    { Effect = "Allow", Action = ["ecr:DescribeImages", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage"], Resource = [for repo in aws_ecr_repository.images : repo.arn] },
    { Effect = "Allow", Action = "s3:PutObject", Resource = "${aws_s3_bucket.files["releases"].arn}/releases/*" },
    { Effect = "Allow", Action = "ssm:SendCommand", Resource = [aws_instance.host.arn, "${local.account_arn}:ssm:${var.aws_region}::document/AWS-RunShellScript"] },
    { Effect = "Allow", Action = "ssm:GetCommandInvocation", Resource = "*" }
  ] })
}
