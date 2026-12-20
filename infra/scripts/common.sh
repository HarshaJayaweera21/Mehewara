# Shared setup for env-up.sh / env-down.sh / deploy.sh (sourced, not run).
set -euo pipefail
# Git Bash on Windows rewrites "/mehewara/..." into a Windows path for aws.exe; turn that off.
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL="*"
export AWS_REGION="${AWS_REGION:-ap-south-1}"
export AWS_DEFAULT_REGION="$AWS_REGION"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../terraform/environment" && pwd)"
DOMAIN="mehewara.bimsarawijewantha.com"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
STATE_BUCKET="mehewara-tfstate-$ACCOUNT_ID"

tf() { terraform -chdir="$ROOT" "$@"; }
tf init -input=false -reconfigure -backend-config="bucket=$STATE_BUCKET" >/dev/null

env_is_up() { [[ -n "$(tf state list 2>/dev/null)" ]]; }

# Runs the EF migration bundle as a one-off task and fails if it doesn't exit 0.
run_migrations() {
  local cluster subnets sg arn code
  cluster="$(tf output -raw cluster_name)"
  subnets="$(tf output -json app_subnet_ids | tr -d '[]" ')"
  sg="$(tf output -raw backend_security_group_id)"
  arn="$(aws ecs run-task --cluster "$cluster" --launch-type FARGATE \
    --task-definition "$(tf output -raw migrations_task_definition)" \
    --network-configuration "awsvpcConfiguration={subnets=[$subnets],securityGroups=[$sg],assignPublicIp=DISABLED}" \
    --query 'tasks[0].taskArn' --output text)"
  echo "migrations task $arn"
  aws ecs wait tasks-stopped --cluster "$cluster" --tasks "$arn"
  code="$(aws ecs describe-tasks --cluster "$cluster" --tasks "$arn" --query 'tasks[0].containers[0].exitCode' --output text)"
  [[ "$code" == "0" ]] || { echo "migrations failed (exit $code), see /ecs/mehewara/migrations logs" >&2; exit 1; }
}

wait_healthy() {
  local cluster
  cluster="$(tf output -raw cluster_name)"
  aws ecs wait services-stable --cluster "$cluster" --services backend ai frontend
  curl --fail --silent --show-error --retry 20 --retry-delay 15 --retry-all-errors "https://$DOMAIN/health"
  echo
  echo "up: https://$DOMAIN"
}
