variable "instance_type" {
  description = "EC2-Instanztyp (laut Kurs nur t2/t3 micro oder small erlaubt)"
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t2.micro", "t2.small", "t3.micro", "t3.small"], var.instance_type)
    error_message = "Nur t2.micro, t2.small, t3.micro oder t3.small sind laut Kursregeln erlaubt."
  }
}

variable "key_name" {
  description = "Name des bestehenden EC2-Key-Pairs für SSH"
  type        = string
  default     = "grocerymate-key"
}

variable "db_password" {
  description = "Master-Passwort der Datenbank (wird in terraform.tfvars gesetzt, nie committen)"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.db_password) >= 8
    error_message = "Das Passwort muss mindestens 8 Zeichen lang sein."
  }
}

variable "ssh_allowed_cidr" {
  description = "Deine öffentliche IP als /32 (nur von dort ist SSH erlaubt). Wird in terraform.tfvars gesetzt, nicht committet."
  type        = string
}

variable "alert_email" {
  description = "E-Mail-Adresse für Alarm-Benachrichtigungen (in terraform.tfvars setzen, nicht committen)"
  type        = string
}

variable "git_branch" {
  description = "Git-Branch, den die Server beim Start aus GitHub holen (muss vorher gepusht sein)"
  type        = string
  default     = "woche-11-hochverfuegbarkeit"
}

variable "app_image_tag" {
  description = "Tag des Images in ECR (die Pipeline übergibt die Commit-SHA)"
  type        = string
  default     = "latest"
}