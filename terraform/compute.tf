# Two EC2 nodes = variant fallback k3s-2-nodes (see ADR 0001):
#   server: public subnet, Elastic IP, k3s control plane + Traefik, NAT for the private subnet
#   agent:  private subnet, no public IP, runs PostgreSQL (StatefulSet pinned by label)
# Both are bootstrapped by user data (cloud-init) and use LabInstanceProfile:
# no AWS keys on the machines or in pods (pods get the role through IMDSv2, hop limit 2).

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "random_password" "k3s_token" {
  length  = 48
  special = false
}

locals {
  common_tpl = {
    prefix      = var.prefix
    k3s_version = var.k3s_version
    k3s_token   = random_password.k3s_token.result
    vpc_cidr    = var.vpc_cidr
    healthcheck = file("${path.module}/../ops/healthcheck.sh")
  }
}

resource "aws_eip" "server" {
  domain = "vpc"
  tags   = { Name = "${var.prefix}-server-eip" }
}

resource "aws_instance" "server" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.server.id]
  iam_instance_profile        = var.instance_profile
  key_name                    = var.key_name
  source_dest_check           = false # it routes (NATs) traffic of the private subnet
  associate_public_ip_address = true
  user_data_replace_on_change = false

  user_data = templatefile("${path.module}/templates/server.sh.tftpl", merge(local.common_tpl, {
    public_ip = aws_eip.server.public_ip
  }))

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # pods (one hop away) can use the instance role
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = { Name = "${var.prefix}-k3s-server" }

  lifecycle {
    # a newer Ubuntu AMI or a bootstrap edit must not restart/recreate the control plane
    ignore_changes = [ami, user_data]
  }
}

resource "aws_eip_association" "server" {
  instance_id   = aws_instance.server.id
  allocation_id = aws_eip.server.id
}

resource "aws_instance" "agent" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.agent.id]
  iam_instance_profile        = var.instance_profile
  key_name                    = var.key_name
  associate_public_ip_address = false

  user_data = templatefile("${path.module}/templates/agent.sh.tftpl", merge(local.common_tpl, {
    server_ip = aws_instance.server.private_ip
  }))

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = { Name = "${var.prefix}-k3s-agent" }

  lifecycle {
    ignore_changes = [ami]
  }

  # the agent needs the NAT route to install k3s
  depends_on = [aws_route_table_association.private]
}
