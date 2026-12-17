
resource "aws_vpc" "main" {
  cidr_block           = "10.20.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.resource_prefix}"
  }
}
resource "aws_subnet" "public_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.20.0.0/24"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "${var.resource_prefix}-public-a"
  }
}
resource "aws_subnet" "public_b" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.20.1.0/24"
  availability_zone = "${var.aws_region}b"

  tags = {
    Name = "${var.resource_prefix}-public-b"
  }
}
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.resource_prefix}"
  }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.resource_prefix}-public"
  }
}
resource "aws_route_table_association" "public_a" {
  subnet_id      = aws_subnet.public_a.id
  route_table_id = aws_route_table.public.id
}
resource "aws_route_table_association" "public_b" {
  subnet_id      = aws_subnet.public_b.id
  route_table_id = aws_route_table.public.id
}
resource "aws_subnet" "private_data_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.20.20.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.resource_prefix}-private-data-a"
  }
}
resource "aws_subnet" "private_data_b" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.20.21.0/24"
  availability_zone       = "${var.aws_region}b"
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.resource_prefix}-private-data-b"
  }
}
resource "aws_db_subnet_group" "main" {
  name        = "${var.resource_prefix}-db"
  description = "Sub-redes privadas do banco de dados"
  subnet_ids = [
    aws_subnet.private_data_a.id,
    aws_subnet.private_data_b.id,
  ]

  tags = {
    Name = "${var.resource_prefix}-db"
  }
}
resource "aws_security_group" "database" {
  name        = "${var.resource_prefix}-database"
  description = "Acesso ao PostgreSQL"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.resource_prefix}-database"
  }
}
