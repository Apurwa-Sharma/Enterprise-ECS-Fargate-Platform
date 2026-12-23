resource "aws_security_group" "django_alb" {
  name        = "django-alb-sg"
  description = "Allow public HTTP traffic to the Django Notes load balancer."
  vpc_id      = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "django-alb-sg"
  })
}

resource "aws_security_group" "django_nginx" {
  name        = "django-nginx-sg"
  description = "Allow HTTP traffic from the Django Notes load balancer."
  vpc_id      = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "django-nginx-sg"
  })
}

resource "aws_security_group" "django_backend" {
  name        = "django-backend-sg"
  description = "Allow Django application traffic from the Nginx tier."
  vpc_id      = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "django-backend-sg"
  })
}

resource "aws_security_group" "django_rds" {
  name        = "django-rds-sg"
  description = "Allow MySQL traffic from the Django backend tier."
  vpc_id      = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "django-rds-sg"
  })
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.django_alb.id
  description       = "Allow public HTTP traffic."
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_nginx_http" {
  security_group_id            = aws_security_group.django_alb.id
  description                  = "Allow HTTP traffic to the Nginx tier."
  referenced_security_group_id = aws_security_group.django_nginx.id
  from_port                    = 80
  ip_protocol                  = "tcp"
  to_port                      = 80
}

resource "aws_vpc_security_group_ingress_rule" "nginx_http_from_alb" {
  security_group_id            = aws_security_group.django_nginx.id
  description                  = "Allow HTTP traffic from the load balancer."
  referenced_security_group_id = aws_security_group.django_alb.id
  from_port                    = 80
  ip_protocol                  = "tcp"
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "nginx_to_backend_http" {
  security_group_id            = aws_security_group.django_nginx.id
  description                  = "Allow application traffic to the Django backend."
  referenced_security_group_id = aws_security_group.django_backend.id
  from_port                    = 8000
  ip_protocol                  = "tcp"
  to_port                      = 8000
}

resource "aws_vpc_security_group_egress_rule" "nginx_https" {
  security_group_id = aws_security_group.django_nginx.id
  description       = "Allow outbound HTTPS for ECS image pulls and logging."
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  ip_protocol       = "tcp"
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "backend_http_from_nginx" {
  security_group_id            = aws_security_group.django_backend.id
  description                  = "Allow application traffic from the Nginx tier."
  referenced_security_group_id = aws_security_group.django_nginx.id
  from_port                    = 8000
  ip_protocol                  = "tcp"
  to_port                      = 8000
}

resource "aws_vpc_security_group_egress_rule" "backend_to_rds_mysql" {
  security_group_id            = aws_security_group.django_backend.id
  description                  = "Allow MySQL traffic to the database tier."
  referenced_security_group_id = aws_security_group.django_rds.id
  from_port                    = 3306
  ip_protocol                  = "tcp"
  to_port                      = 3306
}

resource "aws_vpc_security_group_egress_rule" "backend_https" {
  security_group_id = aws_security_group.django_backend.id
  description       = "Allow outbound HTTPS for ECS image pulls, logging, and secrets."
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  ip_protocol       = "tcp"
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "rds_mysql_from_backend" {
  security_group_id            = aws_security_group.django_rds.id
  description                  = "Allow MySQL traffic from the Django backend."
  referenced_security_group_id = aws_security_group.django_backend.id
  from_port                    = 3306
  ip_protocol                  = "tcp"
  to_port                      = 3306
}