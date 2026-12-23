data "aws_caller_identity" "current" {}

resource "aws_db_subnet_group" "main" {
  name        = "${var.project_name}-${var.environment}-db-subnets"
  description = "Private database subnets for the Django Notes MySQL instance."
  subnet_ids = [
    aws_subnet.this["database_az1"].id,
    aws_subnet.this["database_az2"].id,
  ]

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-db-subnets"
  })
}

resource "aws_db_instance" "mysql" {
  identifier                  = "${var.project_name}-${var.environment}-mysql"
  engine                      = "mysql"
  engine_version              = var.db_engine_version
  instance_class              = var.db_instance_class
  allocated_storage           = 20
  storage_type                = "gp3"
  storage_encrypted           = true
  kms_key_id                  = "arn:aws:kms:ap-south-1:949926374609:key/c80a0b91-0c68-4fd2-a6ad-f104af93c52c"
  db_name                     = var.db_name
  username                    = var.db_username
  manage_master_user_password = true
  port                        = 3306

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.django_rds.id]
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period    = 1
  auto_minor_version_upgrade = true
  deletion_protection        = false
  skip_final_snapshot        = true
  copy_tags_to_snapshot      = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-mysql"
  })
}