resource "aws_service_discovery_http_namespace" "this" {
  name = "mehewara.local"
}

resource "aws_ecs_cluster" "this" {
  name = "mehewara"
  service_connect_defaults {
    namespace = aws_service_discovery_http_namespace.this.arn
  }
}

resource "aws_cloudwatch_log_group" "this" {
  for_each          = toset(["backend", "ai", "frontend", "migrations"])
  name              = "/ecs/mehewara/${each.key}"
  retention_in_days = 7
}

# Role ECS itself uses to pull images, read secrets from SSM and write logs.
data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "mehewara-ecs-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "execution_ssm" {
  name = "read-mehewara-ssm"
  role = aws_iam_role.execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["ssm:GetParameters"], Resource = "${local.ssm_arn}/*" },
      { Effect = "Allow", Action = ["kms:Decrypt"], Resource = "*",
      Condition = { StringEquals = { "kms:ViaService" = "ssm.${data.aws_region.current.region}.amazonaws.com" } } }
    ]
  })
}

locals {
  images = { for k, url in local.persistent.ecr_repository_urls : k => "${url}:${var.image_tag}" }

  log = { for k in ["backend", "ai", "frontend", "migrations"] : k => {
    logDriver = "awslogs"
    options = {
      awslogs-group         = "/ecs/mehewara/${k}"
      awslogs-region        = data.aws_region.current.region
      awslogs-stream-prefix = k
    }
  } }

  ssm = { for name in [
    "db-connection-string", "jwt-key", "internal-ai-api-key", "gemini-api-key",
    "google-client-id", "cloudinary-cloud-name", "cloudinary-api-key", "cloudinary-api-secret"
  ] : name => "${local.ssm_arn}/${name}" }

  env = { for k, v in {
    backend = {
      ASPNETCORE_ENVIRONMENT  = "Production"
      ASPNETCORE_URLS         = "http://+:8080"
      Jwt__Issuer             = "MehewaraAPI"
      Jwt__Audience           = "MehewaraClient"
      Jwt__ExpiryHours        = "24"
      AiService__BaseUrl      = "http://ai-service:8000"
      Swagger__Enabled        = "true"
      Https__Enabled          = "false"
      Cors__AllowedOrigins__0 = "https://${var.domain}"
    }
    ai = {
      DOTNET_API_BASE_URL = "http://backend:8080"
      PORT                = "8000"
      ENVIRONMENT         = "production"
      CORS_ORIGINS        = "http://backend:8080"
    }
  } : k => [for name, value in v : { name = name, value = value }] }

  secrets = {
    backend = [
      { name = "ConnectionStrings__DefaultConnection", valueFrom = local.ssm["db-connection-string"] },
      { name = "Jwt__Key", valueFrom = local.ssm["jwt-key"] },
      { name = "Google__ClientId", valueFrom = local.ssm["google-client-id"] },
      { name = "Cloudinary__CloudName", valueFrom = local.ssm["cloudinary-cloud-name"] },
      { name = "Cloudinary__ApiKey", valueFrom = local.ssm["cloudinary-api-key"] },
      { name = "Cloudinary__ApiSecret", valueFrom = local.ssm["cloudinary-api-secret"] },
      { name = "AiService__InternalApiKey", valueFrom = local.ssm["internal-ai-api-key"] },
    ]
    ai = [
      { name = "INTERNAL_AI_API_KEY", valueFrom = local.ssm["internal-ai-api-key"] },
      { name = "GEMINI_API_KEY", valueFrom = local.ssm["gemini-api-key"] },
    ]
  }
}

resource "aws_ecs_task_definition" "backend" {
  family                   = "mehewara-backend"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.execution.arn
  container_definitions = jsonencode([{
    name             = "backend"
    image            = local.images["backend"]
    essential        = true
    portMappings     = [{ name = "backend", containerPort = 8080, protocol = "tcp" }]
    environment      = local.env["backend"]
    secrets          = local.secrets["backend"]
    logConfiguration = local.log["backend"]
  }])
}

resource "aws_ecs_task_definition" "ai" {
  family                   = "mehewara-ai"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.execution.arn
  container_definitions = jsonencode([{
    name             = "ai-service"
    image            = local.images["ai"]
    essential        = true
    portMappings     = [{ name = "ai-service", containerPort = 8000, protocol = "tcp" }]
    environment      = local.env["ai"]
    secrets          = local.secrets["ai"]
    logConfiguration = local.log["ai"]
    # The slim Python image has no curl, so use Python itself. "/" is the only route without the internal key.
    healthCheck = {
      command     = ["CMD", "python", "-c", "import urllib.request;urllib.request.urlopen('http://localhost:8000/')"]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 30
    }
  }])
}

resource "aws_ecs_task_definition" "frontend" {
  family                   = "mehewara-frontend"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  container_definitions = jsonencode([{
    name             = "frontend"
    image            = local.images["frontend"]
    essential        = true
    portMappings     = [{ name = "frontend", containerPort = 80, protocol = "tcp" }]
    logConfiguration = local.log["frontend"]
  }])
}

resource "aws_ecs_task_definition" "migrations" {
  family                   = "mehewara-migrations"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  container_definitions = jsonencode([{
    name             = "migrations"
    image            = local.images["migrations"]
    essential        = true
    secrets          = [local.secrets["backend"][0]]
    logConfiguration = local.log["migrations"]
  }])
}

locals {
  services = {
    backend = {
      task    = aws_ecs_task_definition.backend.arn
      sg      = aws_security_group.backend.id
      tg      = aws_lb_target_group.backend.arn
      port    = 8080
      sc_name = "backend"
    }
    ai = {
      task    = aws_ecs_task_definition.ai.arn
      sg      = aws_security_group.ai.id
      tg      = null
      port    = 8000
      sc_name = "ai-service"
    }
    frontend = {
      task    = aws_ecs_task_definition.frontend.arn
      sg      = aws_security_group.frontend.id
      tg      = aws_lb_target_group.frontend.arn
      port    = 80
      sc_name = null
    }
  }
}

# Two copies of each service, spread over both AZs; failed copies are replaced automatically
# and a bad deploy rolls back on its own.
resource "aws_ecs_service" "this" {
  for_each        = local.services
  name            = each.key
  cluster         = aws_ecs_cluster.this.id
  task_definition = each.value.task
  desired_count   = 2
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.app[*].id
    security_groups  = [each.value.sg]
    assign_public_ip = false
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  dynamic "load_balancer" {
    for_each = each.value.tg == null ? [] : [1]
    content {
      target_group_arn = each.value.tg
      container_name   = each.key == "ai" ? "ai-service" : each.key
      container_port   = each.value.port
    }
  }

  # Service Connect gives backend and ai-service stable internal names (http://backend:8080, http://ai-service:8000).
  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.this.arn
    dynamic "service" {
      for_each = each.value.sc_name == null ? [] : [each.value.sc_name]
      content {
        port_name = service.value
        client_alias {
          dns_name = service.value
          port     = each.value.port
        }
      }
    }
  }

  depends_on = [aws_lb_listener.https, aws_iam_role_policy.execution_ssm]
}
