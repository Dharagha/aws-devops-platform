variable "aws_region" {
  description = "AWS region to deploy into. Pick the region closest to your users."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix for all resources."
  type        = string
  default     = "demo-api"
}

variable "environment" {
  description = "Environment name (demo, staging, prod)."
  type        = string
  default     = "demo"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "cluster_version" {
  description = "EKS Kubernetes version. Stay on a version in standard support — extended support costs 6x the control-plane fee. Check current versions before applying."
  type        = string
  default     = "1.36"
}

variable "node_instance_types" {
  description = "Instance types for the managed node group. t4g (ARM/Graviton) is cheaper per vCPU; CI builds a multi-arch image."
  type        = list(string)
  default     = ["t4g.medium"]
}

variable "node_desired_size" {
  description = "Desired number of worker nodes."
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Minimum number of worker nodes."
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of worker nodes."
  type        = number
  default     = 4
}

variable "github_repository" {
  description = "GitHub repo allowed to deploy via OIDC, as \"owner/repo\". Leave empty to skip creating the GitHub Actions role."
  type        = string
  default     = ""
}

variable "app_namespace" {
  description = "Kubernetes namespace the app runs in (used for the IRSA trust policy and CI deploy permissions)."
  type        = string
  default     = "demo"
}

variable "app_service_account" {
  description = "Kubernetes service account the app pods run as (used for the IRSA trust policy)."
  type        = string
  default     = "demo-app"
}
