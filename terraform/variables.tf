variable "aws_region" {
  description = "AWS region for the platform."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Project name applied to shared resource tags."
  type        = string
  default     = "django-notes"
}

variable "environment" {
  description = "Environment name applied to shared resource tags."
  type        = string
  default     = "dev"
}

variable "additional_tags" {
  description = "Additional tags to apply to all AWS resources."
  type        = map(string)
  default     = {}
}

variable "notification_email" {
  description = "Email address to subscribe to infrastructure alert notifications."
  type        = string
  sensitive   = true
}

variable "db_name" {
  description = "Name of the MySQL database created in the RDS instance."
  type        = string
  default     = "django_notes"
}

variable "db_username" {
  description = "Master username for the MySQL database."
  type        = string
  default     = "django_admin"
}

variable "db_engine_version" {
  description = "Optional MySQL engine version; leave null to use the AWS default."
  type        = string
  default     = null
}

variable "db_instance_class" {
  description = "RDS DB instance class for the development database."
  type        = string
  default     = "db.t3.micro"
}
