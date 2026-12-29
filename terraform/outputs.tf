output "instance_public_ips" {
  description = "Public IP of every EC2 instance, keyed by instance name."
  value       = { for name, instance in aws_instance.this : name => instance.public_ip }
}

output "runner_public_ip" {
  description = "Public IP of the GitHub Actions self-hosted runner (if defined)."
  value       = try(aws_instance.this["runner"].public_ip, null)
}

output "sonarqube_public_ip" {
  description = "Public IP of the SonarQube server (if defined)."
  value       = try(aws_instance.this["sonarqube"].public_ip, null)
}

output "sonarqube_url" {
  description = "Open this in your browser after Ansible installs SonarQube."
  value       = try("http://${aws_instance.this["sonarqube"].public_ip}:9000", null)
}

output "ansible_inventory_path" {
  description = "Path of the generated Ansible inventory file."
  value       = var.write_ansible_inventory ? local_file.ansible_inventory[0].filename : null
}

output "ssh_to_runner" {
  description = "Example PowerShell SSH command for the runner."
  value       = try("ssh -i ${var.ansible_private_key_path} ${var.ansible_user}@${aws_instance.this["runner"].public_ip}", null)
}
