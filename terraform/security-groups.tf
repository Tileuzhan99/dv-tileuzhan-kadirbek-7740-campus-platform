# Least privilege: from the internet only 80/443 to the server (Traefik).
# SSH and the Kubernetes API only from admin_cidr. The agent (and PostgreSQL
# on it) accepts traffic only from inside the VPC.

resource "aws_security_group" "server" {
  name        = "${var.prefix}-server-sg"
  description = "k3s server: ingress 80/443 public, 22/6443 admin only, all from VPC"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-server-sg" }
}

resource "aws_security_group" "agent" {
  name        = "${var.prefix}-agent-sg"
  description = "k3s agent in the private subnet: traffic from the VPC only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-agent-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "server_http" {
  security_group_id = aws_security_group.server.id
  description       = "HTTP to the Traefik ingress"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "server_https" {
  security_group_id = aws_security_group.server.id
  description       = "HTTPS to the Traefik ingress"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "server_ssh_admin" {
  security_group_id = aws_security_group.server.id
  description       = "SSH from the admin IP only"
  cidr_ipv4         = var.admin_cidr
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

resource "aws_vpc_security_group_ingress_rule" "server_api_admin" {
  security_group_id = aws_security_group.server.id
  description       = "Kubernetes API from the admin IP only"
  cidr_ipv4         = var.admin_cidr
  ip_protocol       = "tcp"
  from_port         = 6443
  to_port           = 6443
}

resource "aws_vpc_security_group_ingress_rule" "server_from_vpc" {
  security_group_id = aws_security_group.server.id
  description       = "Cluster traffic and NAT from inside the VPC"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "agent_from_vpc" {
  security_group_id = aws_security_group.agent.id
  description       = "Cluster traffic from inside the VPC only"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_egress_rule" "server_out" {
  security_group_id = aws_security_group.server.id
  description       = "Outbound: image pulls, AWS APIs, NAT for the private subnet"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_egress_rule" "agent_out" {
  security_group_id = aws_security_group.agent.id
  description       = "Outbound through the NAT instance"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
