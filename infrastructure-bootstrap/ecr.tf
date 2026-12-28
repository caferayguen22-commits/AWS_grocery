resource "aws_ecr_repository" "app" {
  name         = "grocerymate-backend"
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}