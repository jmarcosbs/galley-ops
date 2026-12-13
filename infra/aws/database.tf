resource "aws_db_instance" "main" {
  identifier     = "${var.resource_prefix}-postgres"
  engine         = "postgres"
  engine_version = "17"
  instance_class = "db.t4g.small"

  db_name                     = var.database_name
  username                    = var.database_username
  manage_master_user_password = true

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period   = 7
  deletion_protection       = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "${var.resource_prefix}-postgres-final"

  tags = {
    Name = "${var.resource_prefix}-postgres"
  }
}