terraform {
  # 秘密の値をstateに残さない書き方（ephemeral、_wo）に1.11以上が必要
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

provider "aws" {
  region = var.region

  # すべてのリソースに付くタグ。消し忘れや費用の確認に使う
  default_tags {
    tags = {
      Project   = var.name
      ManagedBy = "terraform"
    }
  }
}
