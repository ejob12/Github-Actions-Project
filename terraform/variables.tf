variable "aws_region" {
  description = "AWS region where the EC2 instances are created."
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Prefix used for instance names and security groups."
  type        = string
  default     = "github-actions-project"
}

variable "key_pair_name" {
  description = "Name of an EXISTING EC2 key pair in AWS (used for SSH)."
  type        = string
}

variable "allowed_ssh_cidrs" {
  description = "IP ranges allowed to connect over SSH (port 22). Use YOUR_IP/32, not 0.0.0.0/0."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "allowed_app_cidrs" {
  description = "IP ranges allowed to reach application ports such as SonarQube 9000."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "ansible_user" {
  description = "Default SSH user for Ubuntu images."
  type        = string
  default     = "ubuntu"
}

variable "ansible_private_key_path" {
  description = "Path to your .pem private key on the Windows machine running Ansible. Use forward slashes."
  type        = string
  default     = "C:/Users/hp/.ssh/my-ec2-key.pem"
}

variable "ssh_common_args" {
  description = "Extra SSH options used by Ansible."
  type        = string
  default     = "-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
}

variable "write_ansible_inventory" {
  description = "Automatically write the Ansible inventory file after apply."
  type        = bool
  default     = true
}

variable "inventory_output_path" {
  description = "Where to write the generated Ansible inventory."
  type        = string
  default     = "../ansible/inventory.ini"
}

variable "instances" {
  description = <<-EOT
    Map of EC2 instances to create. Each entry needs:
      role          - matches an Ansible group name (runner, maven, docker, sonarqube, ...)
      instance_type - EC2 size
      volume_size   - root disk size in GB
      ports         - extra TCP ports to open (SSH 22 is always added)
  EOT
  type = map(object({
    role          = string
    instance_type = string
    volume_size   = number
    ports         = list(number)
  }))
  default = {
    runner = {
      role          = "runner"
      instance_type = "m7i-flex.large"
      volume_size   = 30
      ports         = []
    }
    sonarqube = {
      role          = "sonarqube"
      instance_type = "m7i-flex.large"
      volume_size   = 30
      ports         = [9000]
    }
    maven = {
      role          = "maven"
      instance_type = "m7i-flex.large"
      volume_size   = 20
      ports         = []
    }
    docker = {
      role          = "docker"
      instance_type = "m7i-flex.large"
      volume_size   = 20
      ports         = [8080]
    }
  }
}
