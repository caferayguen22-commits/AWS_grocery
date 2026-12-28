terraform {
  backend "s3" {
    bucket       = "grocerymate-tfstate-cafer"
    key          = "grocerymate/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}