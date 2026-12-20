terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "llm-eks-tfstate-a8f3k9"
    key          = "infra/terraform.tfstate"
    region       = "eu-north-1"
    profile      = "llm-tf"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region  = "eu-north-1"
  profile = "llm-tf"

  default_tags {
    tags = {
      Project   = "llm-eks"
      ManagedBy = "terraform"
    }
  }
}
