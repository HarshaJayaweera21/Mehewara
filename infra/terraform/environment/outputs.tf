output "cluster_name" { value = aws_ecs_cluster.this.name }
output "migrations_task_definition" { value = aws_ecs_task_definition.migrations.arn }
output "app_subnet_ids" { value = aws_subnet.app[*].id }
output "backend_security_group_id" { value = aws_security_group.backend.id }
output "db_address" { value = aws_db_instance.this.address }
output "final_snapshot_id" { value = var.final_snapshot_id }
output "snapshot_id" { value = var.snapshot_id }
