#!/usr/bin/env bash
# Destroys the on-demand environment. RDS takes a final snapshot first; only the newest 3 are kept.
source "$(dirname "$0")/common.sh"

if ! env_is_up; then
  echo "environment not running, nothing to do"
  exit 0
fi

VARS=(-var "state_bucket=$STATE_BUCKET"
      -var "image_tag=$(aws ssm get-parameter --name /mehewara/image-tag --query Parameter.Value --output text)"
      -var "snapshot_id=$(tf output -raw snapshot_id)"
      -var "final_snapshot_id=$(tf output -raw final_snapshot_id)")

# The Service Connect namespace can refuse deletion until ECS finishes removing its services; retry once.
tf destroy -input=false -auto-approve "${VARS[@]}" || { echo "destroy failed, retrying in 60s"; sleep 60; tf destroy -input=false -auto-approve "${VARS[@]}"; }

aws rds describe-db-snapshots --snapshot-type manual \
  --query "reverse(sort_by(DBSnapshots[?starts_with(DBSnapshotIdentifier,'mehewara-final-')],&SnapshotCreateTime))[3:].DBSnapshotIdentifier" \
  --output text | tr '\t' '\n' | while read -r old; do
  [[ -n "$old" && "$old" != "None" ]] || continue
  echo "deleting old snapshot $old"
  aws rds delete-db-snapshot --db-snapshot-identifier "$old" >/dev/null
done
echo "down"
