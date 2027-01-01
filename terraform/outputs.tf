output "url" {
  description = "アプリのURL"
  value       = "http://${aws_lb.main.dns_name}"
}

output "region" {
  value = var.region
}

output "ecr_registry" {
  value = split("/", aws_ecr_repository.app["php"].repository_url)[0]
}

output "ecr_php" {
  value = aws_ecr_repository.app["php"].repository_url
}

output "ecr_nginx" {
  value = aws_ecr_repository.app["nginx"].repository_url
}

output "cluster" {
  value = aws_ecs_cluster.main.name
}

output "service" {
  value = aws_ecs_service.app.name
}

output "migrate_task" {
  value = aws_ecs_task_definition.migrate.family
}

output "app_secret" {
  value = aws_secretsmanager_secret.app.name
}

output "run_task_network" {
  description = "aws ecs run-task の --network-configuration に渡す値"
  value = jsonencode({
    awsvpcConfiguration = {
      subnets        = [for s in aws_subnet.private : s.id]
      securityGroups = [aws_security_group.app.id]
      assignPublicIp = "DISABLED"
    }
  })
}
