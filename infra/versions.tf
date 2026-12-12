terraform {
  required_version = ">= 1.9"
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 6.75" }
    tls    = { source = "hashicorp/tls", version = "~> 4.1" }
    random = { source = "hashicorp/random", version = "~> 3.7" }
  }
}

provider "aws" {
  region  = var.region
  profile = var.aws_profile
  default_tags {
    tags = {
      Project   = var.project
      Ephemeral = "true"
      ManagedBy = "terraform"
      Owner     = var.owner
    }
  }
}
