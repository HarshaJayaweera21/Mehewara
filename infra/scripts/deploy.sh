#!/usr/bin/env bash
# Rolls the running environment to a new image tag. Does nothing if the environment is down.
# Usage: deploy.sh <image_tag>
source "$(dirname "$0")/common.sh"
TAG="${1:?usage: deploy.sh <image_tag>}"

if ! env_is_up; then
  echo "environment down, images pushed only"
  exit 0
fi

VARS=(-var "state_bucket=$STATE_BUCKET" -var "image_tag=$TAG"
      -var "snapshot_id=$(tf output -raw snapshot_id)"
      -var "final_snapshot_id=$(tf output -raw final_snapshot_id)")

# Migrate before the new code goes live: update only the migrations task definition first.
tf apply -input=false -auto-approve "${VARS[@]}" -target=aws_ecs_task_definition.migrations
run_migrations
tf apply -input=false -auto-approve "${VARS[@]}"
wait_healthy
