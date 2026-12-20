resource "aws_db_subnet_group" "this" {
  name       = "mehewara"
  subnet_ids = aws_subnet.db[*].id
}

# The password lives in SSM; reading it here puts it in (encrypted, private) state.
# A restored snapshot keeps its original password, so this value must never change.
data "aws_ssm_parameter" "db_password" {
  name = "/mehewara/db-password"
}

resource "aws_db_instance" "this" {
  identifier                = "mehewara"
  engine                    = "postgres"
  engine_version            = "16"
  instance_class            = "db.t4g.micro"
  multi_az                  = true
  allocated_storage         = 20
  storage_type              = "gp3"
  storage_encrypted         = true
  db_subnet_group_name      = aws_db_subnet_group.this.name
  vpc_security_group_ids    = [aws_security_group.db.id]
  publicly_accessible       = false
  db_name                   = var.snapshot_id == "" ? "mehewara" : null
  username                  = "mehewara"
  password                  = data.aws_ssm_parameter.db_password.value
  snapshot_identifier       = var.snapshot_id != "" ? var.snapshot_id : null
  skip_final_snapshot       = false
  final_snapshot_identifier = var.final_snapshot_id
  deletion_protection       = false
  apply_immediately         = true
  backup_retention_period   = 1

  lifecycle {
    ignore_changes = [snapshot_identifier, db_name]
  }
}
