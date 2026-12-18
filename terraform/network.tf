locals {
  public_subnet_cidr  = cidrsubnet(var.vpc_cidr, 8, 1) # 10.185.1.0/24  k3s server, Traefik ingress
  private_subnet_cidr = cidrsubnet(var.vpc_cidr, 8, 2) # 10.185.2.0/24  k3s agent, PostgreSQL
}

data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.prefix}-vpc" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.prefix}-igw" }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = local.public_subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = false # only the server gets a public IP (Elastic IP)
  tags                    = { Name = "${var.prefix}-public" }
}

resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = local.private_subnet_cidr
  availability_zone = data.aws_availability_zones.available.names[0]
  tags              = { Name = "${var.prefix}-private" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = { Name = "${var.prefix}-public-rt" }
}

# Private subnet: no route from the internet at all. Outbound traffic (image
# pulls, AWS APIs) goes through the k3s server acting as a NAT instance, so
# we don't pay for a NAT gateway (see ADR 0002).
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block           = "0.0.0.0/0"
    network_interface_id = aws_instance.server.primary_network_interface_id
  }
  tags = { Name = "${var.prefix}-private-rt" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# S3 gateway endpoint: free; backups and uploads never leave the AWS network.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.public.id, aws_route_table.private.id]
  tags              = { Name = "${var.prefix}-s3-endpoint" }
}

# Default security group of the VPC: no rules at all.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id
}
