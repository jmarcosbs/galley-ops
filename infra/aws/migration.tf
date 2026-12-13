resource "aws_security_group" "migration" {
  name        = "${var.resource_prefix}-migration"
  description = "Acesso temporario para migracao do banco"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.resource_prefix}-migration"
  }
}

resource "aws_vpc_security_group_egress_rule" "migration_outbound" {
  security_group_id = aws_security_group.migration.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "database_from_migration" {
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_security_group.migration.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

data "aws_iam_policy_document" "migration_ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "migration_ec2" {
  name               = "${var.resource_prefix}-migration-ec2"
  assume_role_policy = data.aws_iam_policy_document.migration_ec2_trust.json
}

resource "aws_iam_role_policy_attachment" "migration_ec2_ssm" {
  role       = aws_iam_role.migration_ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "migration_ec2" {
  name = "${var.resource_prefix}-migration-ec2"
  role = aws_iam_role.migration_ec2.name
}

resource "aws_instance" "migration" {
  ami                         = var.migration_ami_id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.migration.id]
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.migration_ec2.name

  metadata_options {
    http_tokens = "required"
  }

  lifecycle {
    ignore_changes = [associate_public_ip_address]
  }

  tags = {
    Name = "${var.resource_prefix}-migration"
  }

  depends_on = [aws_iam_role_policy_attachment.migration_ec2_ssm]
}

resource "aws_ec2_instance_state" "migration" {
  instance_id = aws_instance.migration.id
  state       = "stopped"
}