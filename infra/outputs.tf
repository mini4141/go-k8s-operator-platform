output "cluster_name" { value = aws_eks_cluster.main.name }
output "region" { value = var.region }
output "ecr_registry" { value = split("/", aws_ecr_repository.images["tenant-operator"].repository_url)[0] }
output "ecr_prefix" { value = "${split("/", aws_ecr_repository.images["tenant-operator"].repository_url)[0]}/${var.project}" }
output "export_bucket" { value = aws_s3_bucket.exports.bucket }
output "api_role_arn" { value = aws_iam_role.api.arn }
output "node_group" { value = aws_eks_node_group.main.node_group_name }
