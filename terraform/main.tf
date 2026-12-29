###############################################################################
# Terraform: create EC2 instances for your GitHub Actions lab
# Run from this folder with PowerShell: terraform init / plan / apply
###############################################################################

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# Look up the newest Ubuntu 22.04 LTS image owned by Canonical.
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Use the account's default VPC so you do not have to build networking first.
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

locals {
  subnet_id = data.aws_subnets.default.ids[0]

  # Small, plain map used to build the Ansible inventory file.
  inventory_hosts = {
    for name, instance in aws_instance.this : name => {
      public_ip = instance.public_ip
      role      = instance.tags["Role"]
    }
  }

  roles = distinct([for host in local.inventory_hosts : host.role])
}

# One security group per instance. Port 22 (SSH) is open to allowed_ssh_cidrs;
# any extra application ports are open to allowed_app_cidrs.
resource "aws_security_group" "instance" {
  for_each    = var.instances
  name        = "${var.project_name}-${each.key}-sg"
  description = "Security group for ${each.key} (role: ${each.value.role})"
  vpc_id      = data.aws_vpc.default.id

  dynamic "ingress" {
    for_each = toset(concat([22], each.value.ports))
    content {
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = ingress.value == 22 ? var.allowed_ssh_cidrs : var.allowed_app_cidrs
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name      = "${var.project_name}-${each.key}-sg"
    Role      = each.value.role
    ManagedBy = "terraform"
  }
}

# The EC2 instances. Ansible installs the software afterwards (no user_data here).
resource "aws_instance" "this" {
  for_each = var.instances

  ami                         = data.aws_ami.ubuntu.id
  instance_type               = each.value.instance_type
  subnet_id                   = local.subnet_id
  vpc_security_group_ids      = [aws_security_group.instance[each.key].id]
  key_name                    = var.key_pair_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = each.value.volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name      = "${var.project_name}-${each.key}"
    Role      = each.value.role
    ManagedBy = "terraform"
  }
}

# Automatically write ../ansible/inventory.ini so Ansible knows the public IPs.
resource "local_file" "ansible_inventory" {
  count    = var.write_ansible_inventory ? 1 : 0
  filename = var.inventory_output_path
  content = templatefile("${path.module}/inventory.tpl", {
    roles                    = local.roles
    inventory_hosts          = local.inventory_hosts
    ansible_user             = var.ansible_user
    ansible_private_key_path = var.ansible_private_key_path
    ssh_common_args          = var.ssh_common_args
  })
}
