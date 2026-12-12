variable "project" {
  type    = string
  default = "go-k8s-operator-platform"
}
variable "owner" {
  type    = string
  default = "alvieirvansyah"
}
variable "region" {
  type    = string
  default = "ap-southeast-2"
}
variable "aws_profile" {
  type    = string
  default = "deployer"
}
variable "cluster_version" {
  type    = string
  default = "1.35"
}
variable "node_instance_type" {
  type    = string
  default = "m7i-flex.large"
}
variable "images" {
  description = "ECR repositories, one per image"
  type        = list(string)
  default     = ["tenant-operator", "platform-api", "platform-mcp", "tenant-app", "gitserver"]
}
