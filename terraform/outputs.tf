output "cluster_name" {
  description = "EKS cluster name."
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "EKS API server endpoint."
  value       = aws_eks_cluster.main.endpoint
}

output "aws_region" {
  description = "Region everything was deployed into."
  value       = var.aws_region
}

output "ecr_repository_url" {
  description = "Push the app image here; set as image.repository in Helm values."
  value       = aws_ecr_repository.app.repository_url
}

output "app_irsa_role_arn" {
  description = "Set as serviceAccount.roleArn in Helm values for IRSA."
  value       = aws_iam_role.app.arn
}

output "github_actions_role_arn" {
  description = "Set as the AWS_ROLE_ARN variable in GitHub Actions (empty if github_repository was not set)."
  value       = var.github_repository != "" ? aws_iam_role.github_actions[0].arn : ""
}

output "kubeconfig_command" {
  description = "Run this to point kubectl at the cluster."
  value       = "aws eks update-kubeconfig --name ${aws_eks_cluster.main.name} --region ${var.aws_region}"
}
