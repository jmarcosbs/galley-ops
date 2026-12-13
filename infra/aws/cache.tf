resource "aws_elasticache_subnet_group" "main" {
  name        = "${var.resource_prefix}-cache"
  description = "Sub-redes privadas do cache"
  subnet_ids = [
    aws_subnet.private_data_a.id,
    aws_subnet.private_data_b.id,
  ]
}

resource "aws_security_group" "cache" {
  name        = "${var.resource_prefix}-cache"
  description = "Acesso ao cache pela aplicacao"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.resource_prefix}-cache"
  }
}

resource "aws_vpc_security_group_ingress_rule" "cache_from_app" {
  security_group_id            = aws_security_group.cache.id
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 6379
  to_port                      = 6379
  ip_protocol                  = "tcp"
}

resource "aws_elasticache_replication_group" "main" {
  replication_group_id       = "${var.resource_prefix}-redis"
  description                = "Redis para Celery, cache e WebSockets"
  engine                     = "redis"
  engine_version             = "7.1"
  node_type                  = "cache.t4g.micro"
  num_cache_clusters         = 1
  automatic_failover_enabled = false
  cluster_mode               = "disabled"

  parameter_group_name = "default.redis7"
  subnet_group_name    = aws_elasticache_subnet_group.main.name
  security_group_ids   = [aws_security_group.cache.id]
  port                 = 6379

  at_rest_encryption_enabled = true
  transit_encryption_enabled = true

  tags = {
    Name = "${var.resource_prefix}-redis"
  }
}