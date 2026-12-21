terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  # For a real client, store state remotely with locking, e.g.:
  # backend "s3" {
  #   bucket       = "my-company-terraform-state"
  #   key          = "demo-api/terraform.tfstate"
  #   region       = "us-east-1"
  #   dynamodb_table = "terraform-locks"
  #   encrypt      = true
  # }
  # This demo keeps local state so it can be torn down with one command.
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Portfolio   = "demo"
    }
  }
}
