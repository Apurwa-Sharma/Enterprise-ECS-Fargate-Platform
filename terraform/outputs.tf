output "backend_ecr_repository_url" {
  description = "URL of the private ECR repository for the Django backend image."
  value       = aws_ecr_repository.django_notes_backend.repository_url
}

output "nginx_ecr_repository_url" {
  description = "URL of the private ECR repository for the ECS Nginx image."
  value       = aws_ecr_repository.django_notes_nginx.repository_url
}

output "vpc_id" {
  description = "ID of the platform VPC."
  value       = aws_vpc.main.id
}

output "vpc_cidr_block" {
  description = "IPv4 CIDR block of the platform VPC."
  value       = aws_vpc.main.cidr_block
}

output "public_subnet_ids" {
  description = "IDs of the public subnets, keyed by Availability Zone."
  value = {
    az1 = aws_subnet.this["public_az1"].id
    az2 = aws_subnet.this["public_az2"].id
  }
}

output "ecs_private_subnet_ids" {
  description = "IDs of the private ECS subnets, keyed by Availability Zone."
  value = {
    az1 = aws_subnet.this["ecs_az1"].id
    az2 = aws_subnet.this["ecs_az2"].id
  }
}

output "database_private_subnet_ids" {
  description = "IDs of the private database subnets, keyed by Availability Zone."
  value = {
    az1 = aws_subnet.this["database_az1"].id
    az2 = aws_subnet.this["database_az2"].id
  }
}

output "alb_security_group_id" {
  description = "ID of the Django Notes load balancer security group."
  value       = aws_security_group.django_alb.id
}

output "nginx_security_group_id" {
  description = "ID of the Django Notes Nginx security group."
  value       = aws_security_group.django_nginx.id
}

output "backend_security_group_id" {
  description = "ID of the Django Notes backend security group."
  value       = aws_security_group.django_backend.id
}

output "rds_security_group_id" {
  description = "ID of the Django Notes RDS security group."
  value       = aws_security_group.django_rds.id
}

output "ecs_task_execution_role_arn" {
  description = "ARN of the ECS task execution role."
  value       = aws_iam_role.ecs_task_execution.arn
}

output "ecs_task_role_arn" {
  description = "ARN of the Django backend ECS task role."
  value       = aws_iam_role.ecs_task.arn
}

output "rds_endpoint" {
  description = "Network endpoint of the private MySQL database."
  value       = aws_db_instance.mysql.address
}

output "rds_port" {
  description = "Port used by the MySQL database."
  value       = aws_db_instance.mysql.port
}

output "rds_database_name" {
  description = "Name of the MySQL database."
  value       = aws_db_instance.mysql.db_name
}

output "sns_alerts_topic_arn" {
  description = "ARN of the SNS topic used for infrastructure alert notifications."
  value       = aws_sns_topic.alerts.arn
}