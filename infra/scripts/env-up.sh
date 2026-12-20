#!/usr/bin/env bash
# Creates the on-demand environment, restoring the database from the latest snapshot if one exists.
source "$(dirname "$0")/common.sh"

TAG="$(aws ssm get-parameter --name /mehewara/image-tag --query Parameter.Value --output text)"
[[ "$TAG" == "none" ]] && { echo "no images pushed yet: run the aws-deploy workflow first" >&2; exit 1; }

SNAPSHOT="$(aws rds describe-db-snapshots --snapshot-type manual \
  --query "reverse(sort_by(DBSnapshots[?starts_with(DBSnapshotIdentifier,'mehewara-final-')],&SnapshotCreateTime))[0].DBSnapshotIdentifier" \
  --output text)"
[[ "$SNAPSHOT" == "None" ]] && SNAPSHOT=""
echo "image tag: $TAG; restoring from: ${SNAPSHOT:-<fresh database>}"

VARS=(-var "state_bucket=$STATE_BUCKET" -var "image_tag=$TAG" -var "snapshot_id=$SNAPSHOT"
      -var "final_snapshot_id=mehewara-final-$(date -u +%Y%m%d%H%M%S)")

# Database first: ECS needs its connection string in SSM before the services start.
tf apply -input=false -auto-approve "${VARS[@]}" -target=aws_db_instance.this
DB_HOST="$(tf output -raw db_address)"
DB_PASS="$(aws ssm get-parameter --name /mehewara/db-password --with-decryption --query Parameter.Value --output text)"
aws ssm put-parameter --name /mehewara/db-connection-string --type SecureString --overwrite \
  --value "Host=$DB_HOST;Port=5432;Database=mehewara;Username=mehewara;Password=$DB_PASS" >/dev/null

tf apply -input=false -auto-approve "${VARS[@]}"
run_migrations
wait_healthy
