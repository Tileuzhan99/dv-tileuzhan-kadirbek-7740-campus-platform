output "public_ip" {
  description = "Elastic IP of the k3s server: the app is at http://<this>/"
  value       = aws_eip.server.public_ip
}

output "app_url" {
  value = "http://${aws_eip.server.public_ip}/"
}

output "kubeconfig_command" {
  description = "Copy the kubeconfig from the server (SSH only from admin_cidr)"
  value       = "ssh -i labsuser.pem ubuntu@${aws_eip.server.public_ip} sudo cat /etc/rancher/k3s/k3s.yaml | sed 's/127.0.0.1/${aws_eip.server.public_ip}/' > kubeconfig.yaml"
}

output "agent_private_ip" {
  description = "The agent has no public IP"
  value       = aws_instance.agent.private_ip
}

output "registry" {
  value = aws_ecr_repository.app.repository_url
}

output "backup_bucket" {
  value = "s3://${aws_s3_bucket.backups.bucket}"
}

output "uploads_bucket" {
  value = aws_s3_bucket.uploads.bucket
}

output "ssm_parameters" {
  value = [for p in aws_ssm_parameter.secrets : p.name]
}

output "subnets" {
  value = {
    vpc     = aws_vpc.main.cidr_block
    public  = aws_subnet.public.cidr_block
    private = aws_subnet.private.cidr_block
  }
}
