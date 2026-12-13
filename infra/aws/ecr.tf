resource "aws_ecr_repository" "service" {
  name                 = "${var.resource_prefix}-service"
  image_tag_mutability = "IMMUTABLE"

  tags = {
    Name = "${var.resource_prefix}-service"
  }
}

resource "aws_ecs_cluster" "main" {
  name = var.resource_prefix

  tags = {
    Name = "${var.resource_prefix}"
  }
}