resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${var.resource_prefix}"
  retention_in_days = 14

  tags = {
    Name = "${var.resource_prefix}-ecs"
  }
}