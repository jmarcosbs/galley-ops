resource "aws_ebs_volume" "data" {
  availability_zone = var.availability_zone
  size              = var.data_disk_gib
  type              = "gp3"
  encrypted         = true
  tags              = { Name = "${var.resource_prefix}-data" }
  lifecycle { prevent_destroy = true }
}
resource "aws_instance" "host" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [aws_security_group.host.id]
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.host.name
  credit_specification { cpu_credits = "standard" }
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 12
    encrypted             = true
    delete_on_termination = true
  }
  user_data = templatefile("${path.module}/bootstrap.sh.tftpl", {
    volume_id = replace(aws_ebs_volume.data.id, "-", "")
    region    = var.aws_region
  })
  user_data_replace_on_change = true
  tags                        = { Name = var.resource_prefix }
  depends_on                  = [aws_vpc_security_group_egress_rule.outbound, aws_iam_role_policy_attachment.ssm]
}
resource "aws_volume_attachment" "data" {
  device_name                    = "/dev/sdf"
  volume_id                      = aws_ebs_volume.data.id
  instance_id                    = aws_instance.host.id
  stop_instance_before_detaching = true
}
resource "aws_eip" "host" {
  domain   = "vpc"
  instance = aws_instance.host.id
}
