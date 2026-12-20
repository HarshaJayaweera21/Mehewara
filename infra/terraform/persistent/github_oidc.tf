# Lets GitHub Actions log in to AWS with short-lived tokens instead of stored keys.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust" {
  for_each = {
    deploy = "${var.github_sub_prefix}:ref:refs/heads/main"
    plan   = "${var.github_sub_prefix}:pull_request"
  }
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [each.value]
    }
  }
}

# Main branch: builds images, creates/destroys the on-demand environment.
resource "aws_iam_role" "deploy" {
  name               = "mehewara-gha-deploy"
  assume_role_policy = data.aws_iam_policy_document.trust["deploy"].json
}

resource "aws_iam_role_policy_attachment" "deploy_power" {
  role       = aws_iam_role.deploy.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

# PowerUser excludes IAM; the environment needs to manage its own mehewara-* roles.
resource "aws_iam_role_policy" "deploy_iam" {
  name = "manage-mehewara-roles"
  role = aws_iam_role.deploy.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["iam:*Role*", "iam:PassRole", "iam:*RolePolicy*"]
      Resource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/mehewara-*"
    }]
  })
}

# Pull requests: read-only, for terraform plan in CI.
resource "aws_iam_role" "plan" {
  name               = "mehewara-gha-plan"
  assume_role_policy = data.aws_iam_policy_document.trust["plan"].json
}

resource "aws_iam_role_policy_attachment" "plan_readonly" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}
