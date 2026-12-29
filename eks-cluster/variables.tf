variable "aws_region" {
  description = "AWS region for the EKS cluster (matches the existing workflow's eu-north-1)."
  type        = string
  default     = "eu-north-1"
}

variable "cluster_name" {
  description = "Name of the EKS cluster."
  type        = string
  default     = "bankapp-eks"
}

variable "kubernetes_version" {
  description = "Kubernetes version, e.g. '1.31'. Leave null to use AWS's default version."
  type        = string
  default     = null
}

variable "vpc_cidr" {
  description = "CIDR block of the new VPC created for this cluster."
  type        = string
  default     = "10.0.0.0/16"
}

variable "allowed_cluster_cidrs" {
  description = "IP ranges allowed to reach the public EKS API endpoint. Restrict to your IP."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_instance_types" {
  description = "EC2 instance types for the worker nodes."
  type        = list(string)
  default     = ["m7i-flex.large"]
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT."
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "Use ON_DEMAND or SPOT."
  }
}

variable "node_disk_size" {
  description = "Disk size in GB for each worker node."
  type        = number
  default     = 30
}

variable "node_desired_size" {
  description = "Number of worker nodes to start."
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Minimum number of worker nodes."
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Maximum number of worker nodes."
  type        = number
  default     = 3
}

variable "deployer_iam_arn" {
  description = "Optional IAM user/role ARN used by GitHub Actions; granted cluster admin access."
  type        = string
  default     = ""
}
