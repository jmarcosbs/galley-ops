resource "aws_ecs_task_definition" "web" {
  family                   = "${var.resource_prefix}-web"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "web"
      image     = local.ecs_image
      essential = true
      command = [
        "gunicorn", "core.wsgi:application",
        "--bind", "0.0.0.0:8000",
        "--workers", "2",
        "--threads", "2"
      ]

      portMappings = [
        { containerPort = 8000, protocol = "tcp" }
      ]

      environment = local.ecs_environment
      secrets     = local.ecs_secrets

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.ecs.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = "web"
        }
      }
    }
  ])

  tags = {
    Name = "${var.resource_prefix}-web"
  }
}
