# 0002. The k3s server is the NAT for the private subnet

Status: accepted · 2026-12-18

## Context
The agent node is in a private subnet without public IPs, but it needs outbound internet (k3s install, container images, apt). A NAT gateway costs $0.045/hour plus traffic (~$33/month), a big part of the lab budget.

## Decision
The k3s server (public subnet) is also a NAT instance: `source_dest_check = false`, IP forwarding and an iptables MASQUERADE rule (systemd unit). The private route table sends `0.0.0.0/0` to the server's network interface. S3 traffic uses a free S3 gateway endpoint instead.

## Alternatives
* NAT gateway — managed and highly available, but expensive for this project.
* Public IPs on the agent — simplest, but the database node would be on the internet.

## Consequences
+ No extra cost, the database node stays private.
− If the server is down, the agent has no internet (it does not need it at runtime except for image pulls).
− Egress to the internet is limited to tcp/80 and tcp/443 by the security groups.
