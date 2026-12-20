variable "state_bucket" {
  description = "Terraform state bucket (same one passed to init), used to read persistent/ outputs"
  type        = string
}

variable "image_tag" {
  description = "Git SHA of the images to run"
  type        = string
}

variable "snapshot_id" {
  description = "RDS snapshot to restore from; empty creates a fresh database"
  type        = string
  default     = ""
}

variable "final_snapshot_id" {
  description = "Name of the snapshot RDS takes when the environment is destroyed"
  type        = string
}

# From SSM /mehewara/db-password, passed by the scripts as TF_VAR_db_password.
# Stored in the (encrypted, private) state; a restored snapshot keeps its original password, so it never changes.
variable "db_password" {
  type      = string
  sensitive = true
}

variable "domain" {
  type    = string
  default = "mehewara.bimsarawijewantha.com"
}
