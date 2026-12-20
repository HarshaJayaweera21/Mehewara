# Private network across 2 Availability Zones. Three tiers per AZ:
# public (load balancer, NAT), app (containers), db (Postgres).
resource "aws_vpc" "this" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags                 = { Name = "mehewara" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
}

resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.this.id
  availability_zone       = local.azs[count.index]
  cidr_block              = "10.0.${count.index}.0/24"
  map_public_ip_on_launch = true
  tags                    = { Name = "mehewara-public-${count.index}" }
}

resource "aws_subnet" "app" {
  count             = 2
  vpc_id            = aws_vpc.this.id
  availability_zone = local.azs[count.index]
  cidr_block        = "10.0.${10 + count.index}.0/24"
  tags              = { Name = "mehewara-app-${count.index}" }
}

resource "aws_subnet" "db" {
  count             = 2
  vpc_id            = aws_vpc.this.id
  availability_zone = local.azs[count.index]
  cidr_block        = "10.0.${20 + count.index}.0/24"
  tags              = { Name = "mehewara-db-${count.index}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# One NAT per AZ so losing an AZ doesn't cut the other's outbound internet (Gemini, Cloudinary, ECR).
resource "aws_eip" "nat" {
  count  = 2
  domain = "vpc"
}

resource "aws_nat_gateway" "this" {
  count         = 2
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  depends_on    = [aws_internet_gateway.this]
}

resource "aws_route_table" "app" {
  count  = 2
  vpc_id = aws_vpc.this.id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this[count.index].id
  }
}

resource "aws_route_table_association" "app" {
  count          = 2
  subnet_id      = aws_subnet.app[count.index].id
  route_table_id = aws_route_table.app[count.index].id
}

# Firewalls: each tier only accepts traffic from the tier in front of it.
resource "aws_security_group" "alb" {
  name   = "mehewara-alb"
  vpc_id = aws_vpc.this.id
}

resource "aws_security_group" "backend" {
  name   = "mehewara-backend"
  vpc_id = aws_vpc.this.id
}

resource "aws_security_group" "frontend" {
  name   = "mehewara-frontend"
  vpc_id = aws_vpc.this.id
}

resource "aws_security_group" "ai" {
  name   = "mehewara-ai"
  vpc_id = aws_vpc.this.id
}

resource "aws_security_group" "db" {
  name   = "mehewara-db"
  vpc_id = aws_vpc.this.id
}

locals {
  ingress = {
    alb_http     = { sg = aws_security_group.alb.id, port = 80, cidr = "0.0.0.0/0", from = null }
    alb_https    = { sg = aws_security_group.alb.id, port = 443, cidr = "0.0.0.0/0", from = null }
    backend_alb  = { sg = aws_security_group.backend.id, port = 8080, cidr = null, from = aws_security_group.alb.id }
    backend_ai   = { sg = aws_security_group.backend.id, port = 8080, cidr = null, from = aws_security_group.ai.id }
    frontend_alb = { sg = aws_security_group.frontend.id, port = 80, cidr = null, from = aws_security_group.alb.id }
    ai_backend   = { sg = aws_security_group.ai.id, port = 8000, cidr = null, from = aws_security_group.backend.id }
    db_backend   = { sg = aws_security_group.db.id, port = 5432, cidr = null, from = aws_security_group.backend.id }
  }
  all_sgs = {
    alb      = aws_security_group.alb.id
    backend  = aws_security_group.backend.id
    frontend = aws_security_group.frontend.id
    ai       = aws_security_group.ai.id
  }
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each                     = local.ingress
  security_group_id            = each.value.sg
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
  cidr_ipv4                    = each.value.cidr
  referenced_security_group_id = each.value.from
}

# Outbound allowed for everything except the database.
resource "aws_vpc_security_group_egress_rule" "all" {
  for_each          = local.all_sgs
  security_group_id = each.value
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
