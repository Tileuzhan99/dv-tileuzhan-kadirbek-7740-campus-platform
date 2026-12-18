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

# Egress: inside the VPC anything; to the internet only HTTP/HTTPS (apt, k3s,
# container registries, AWS APIs). DNS goes to the VPC resolver (inside the CIDR).
locals {
  egress = {
    server_vpc   = { sg = aws_security_group.server.id, cidr = var.vpc_cidr, proto = "-1", port = null, why = "cluster traffic inside the VPC" }
    server_http  = { sg = aws_security_group.server.id, cidr = "0.0.0.0/0", proto = "tcp", port = 80, why = "apt, k3s install (and NAT for the agent)" }
    server_https = { sg = aws_security_group.server.id, cidr = "0.0.0.0/0", proto = "tcp", port = 443, why = "registries, AWS APIs (and NAT for the agent)" }
    agent_vpc    = { sg = aws_security_group.agent.id, cidr = var.vpc_cidr, proto = "-1", port = null, why = "cluster traffic inside the VPC" }
    agent_http   = { sg = aws_security_group.agent.id, cidr = "0.0.0.0/0", proto = "tcp", port = 80, why = "apt through the NAT instance" }
    agent_https  = { sg = aws_security_group.agent.id, cidr = "0.0.0.0/0", proto = "tcp", port = 443, why = "registries, AWS APIs through the NAT instance" }
  }
}

resource "aws_vpc_security_group_egress_rule" "egress" {
  for_each          = local.egress
  security_group_id = each.value.sg
  description       = each.value.why
  cidr_ipv4         = each.value.cidr
  ip_protocol       = each.value.proto
  from_port         = each.value.port
  to_port           = each.value.port
}
