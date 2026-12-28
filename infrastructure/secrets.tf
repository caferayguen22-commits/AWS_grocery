resource "random_password" "jwt" {
  length  = 64
  special = false
}

resource "aws_secretsmanager_secret" "db" {
  name                    = "grocerymate/prod/db-credentials"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({
    username   = aws_db_instance.main.username
    password   = var.db_password
    engine     = "postgres"
    host       = aws_db_instance.main.address
    port       = aws_db_instance.main.port
    dbname     = aws_db_instance.main.db_name
    jwt_secret = random_password.jwt.result
  })
}