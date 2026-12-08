terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Zero static credentials: rely on OIDC / environment / IAM role when applying.
provider "aws" {
  region = var.aws_region
}

variable "aws_region" {
  description = "AWS region for the Free Tier S3 artifact bucket"
  type        = string
  default     = "ap-southeast-1"
}

variable "bucket_name" {
  description = "Globally unique S3 bucket name for supply-chain artifacts"
  type        = string
  default     = "povvisal-zero-trust-supply-chain-artifacts"
}

resource "aws_s3_bucket" "artifacts" {
  # checkov:skip=CKV_AWS_18:Access logging bucket omitted to stay within single-bucket demo scope
  # checkov:skip=CKV_AWS_144:Cross-region replication not required for single-region demo artifacts
  # checkov:skip=CKV_AWS_145:SSE-S3 AES256 used instead of paid KMS CMK to stay Free Tier
  # checkov:skip=CKV2_AWS_61:Lifecycle configuration not required for ephemeral demo bucket
  # checkov:skip=CKV2_AWS_62:Event notifications not required for static artifact store
  bucket = var.bucket_name

  tags = {
    Project     = "zero-trust-supply-chain"
    Environment = "demo"
    ManagedBy   = "terraform"
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  versioning_configuration {
    status = "Enabled"
  }
}
