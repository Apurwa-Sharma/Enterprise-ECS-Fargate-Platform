data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  availability_zones = slice(data.aws_availability_zones.available.names, 0, 2)

  subnet_configs = {
    public_az1 = {
      name                 = "public-az1"
      cidr_block           = "10.0.1.0/24"
      availability_zone    = local.availability_zones[0]
      route_table          = "public"
      map_public_ip_launch = true
    }
    public_az2 = {
      name                 = "public-az2"
      cidr_block           = "10.0.2.0/24"
      availability_zone    = local.availability_zones[1]
      route_table          = "public"
      map_public_ip_launch = true
    }
    ecs_az1 = {
      name                 = "ecs-az1"
      cidr_block           = "10.0.11.0/24"
      availability_zone    = local.availability_zones[0]
      route_table          = "ecs"
      map_public_ip_launch = false
    }
    ecs_az2 = {
      name                 = "ecs-az2"
      cidr_block           = "10.0.12.0/24"
      availability_zone    = local.availability_zones[1]
      route_table          = "ecs"
      map_public_ip_launch = false
    }
    database_az1 = {
      name                 = "database-az1"
      cidr_block           = "10.0.21.0/24"
      availability_zone    = local.availability_zones[0]
      route_table          = "database"
      map_public_ip_launch = false
    }
    database_az2 = {
      name                 = "database-az2"
      cidr_block           = "10.0.22.0/24"
      availability_zone    = local.availability_zones[1]
      route_table          = "database"
      map_public_ip_launch = false
    }
  }

  subnet_route_table_ids = {
    public   = aws_route_table.public.id
    ecs      = aws_route_table.ecs_private.id
    database = aws_route_table.database_private.id
  }
}

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

resource "aws_subnet" "this" {
  for_each = local.subnet_configs

  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.cidr_block
  availability_zone       = each.value.availability_zone
  map_public_ip_on_launch = each.value.map_public_ip_launch

  tags = {
    Name = "${var.project_name}-${each.value.name}"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-public"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table" "ecs_private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-ecs-private"
  }
}

resource "aws_route_table" "database_private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-database-private"
  }
}

resource "aws_eip" "ecs_nat" {
  domain = "vpc"

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-ecs-nat-eip"
  })
}

resource "aws_nat_gateway" "ecs" {
  allocation_id = aws_eip.ecs_nat.id
  subnet_id     = aws_subnet.this["public_az1"].id

  depends_on = [
    aws_route.public_internet,
    aws_route_table_association.this["public_az1"],
  ]

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-ecs-nat"
  })
}

resource "aws_route" "ecs_nat" {
  route_table_id         = aws_route_table.ecs_private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.ecs.id
}

resource "aws_route_table_association" "this" {
  for_each = local.subnet_configs

  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = local.subnet_route_table_ids[each.value.route_table]
}