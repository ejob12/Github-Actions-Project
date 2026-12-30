output "instance_public_ips" {
  description = "Public IP of every EC2 instance, keyed by instance name."
  value       = { for name, instance in aws_instance.this : name => instance.public_ip }
}

output "runner_public_ip" {
  description = "Public IP of the GitHub Actions self-hosted runner."
  value       = try(aws_instance.this["runner"].public_ip, null)
}

output "sonarqube_public_ip" {
  description = "Public IP of the SonarQube server."
  value       = try(aws_instance.this["sonarqube"].public_ip, null)
}

output "ssh_login_runner" {
  description = "SSH command for the self-hosted runner (run in PowerShell)."
  value       = try("ssh -i ${var.ansible_private_key_path} ${var.ansible_user}@${aws_instance.this["runner"].public_ip}", null)
}

output "ssh_login_sonarqube" {
  description = "SSH command for the SonarQube server (run in PowerShell)."
  value       = try("ssh -i ${var.ansible_private_key_path} ${var.ansible_user}@${aws_instance.this["sonarqube"].public_ip}", null)
}

output "ssh_login_commands" {
  description = "SSH login commands for both instances, printed after terraform apply."
  value       = <<-EOT
    # Self-hosted runner:
    ${try("ssh -i ${var.ansible_private_key_path} ${var.ansible_user}@${aws_instance.this["runner"].public_ip}", "# runner not defined")}

    # SonarQube server:
    ${try("ssh -i ${var.ansible_private_key_path} ${var.ansible_user}@${aws_instance.this["sonarqube"].public_ip}", "# sonarqube not defined")}
  EOT
}

output "sonarqube_url" {
  description = "Open this in your browser after Ansible installs SonarQube."
  value       = try("http://${aws_instance.this["sonarqube"].public_ip}:9000", null)
}

output "ansible_inventory_path" {
  description = "Path of the generated Ansible inventory file."
  value       = var.write_ansible_inventory ? local_file.ansible_inventory[0].filename : null
}
