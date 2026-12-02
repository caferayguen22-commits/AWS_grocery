# Tresor, in dem die Sicherungen liegen (force_destroy: beim Abbau werden die Sicherungen mitgelöscht)
resource "aws_backup_vault" "main" {
  name          = "grocerymate-backup-vault"
  force_destroy = true
}

# Rolle, mit der AWS Backup die Datenbank sichern darf
resource "aws_iam_role" "backup" {
  name = "grocerymate-backup-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

# Backup-Plan: täglich um 02:00 UTC eine Sicherung, 14 Tage aufbewahren
resource "aws_backup_plan" "main" {
  name = "grocerymate-backup-plan"

  rule {
    rule_name         = "daily-rds-snapshot"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 2 * * ? *)"

    lifecycle {
      delete_after = 14
    }
  }
}

# Auswahl: welche Ressource gesichert wird (die Datenbank)
resource "aws_backup_selection" "db" {
  name         = "grocerymate-db-selection"
  iam_role_arn = aws_iam_role.backup.arn
  plan_id      = aws_backup_plan.main.id
  resources    = [aws_db_instance.main.arn]
}