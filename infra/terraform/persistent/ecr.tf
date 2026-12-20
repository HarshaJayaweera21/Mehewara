locals {
  repos = ["backend", "ai", "frontend", "migrations"]
}

resource "aws_ecr_repository" "this" {
  for_each             = toset(local.repos)
  name                 = "mehewara-${each.key}"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true
  image_scanning_configuration { scan_on_push = true }
}

resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep last 10 images"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 10 }
      action       = { type = "expire" }
    }]
  })
}

# Git SHA of the images the environment should run; written by the deploy workflow.
resource "aws_ssm_parameter" "image_tag" {
  name  = "/mehewara/image-tag"
  type  = "String"
  value = "none"
  lifecycle { ignore_changes = [value] }
}
