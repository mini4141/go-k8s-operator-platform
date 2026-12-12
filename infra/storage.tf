resource "aws_ecr_repository" "images" {
  for_each             = toset(var.images)
  name                 = "${var.project}/${each.value}"
  image_tag_mutability = "MUTABLE"
  force_delete         = true
}

resource "random_id" "bucket" {
  byte_length = 3
}

resource "aws_s3_bucket" "exports" {
  bucket        = "${var.project}-exports-${random_id.bucket.hex}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "exports" {
  bucket                  = aws_s3_bucket.exports.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
