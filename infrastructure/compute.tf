# Aktuelles Amazon Linux 2023 aus dem offiziellen AWS-Parameter (statt einer fest eingetragenen AMI-ID)
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# ECR-Repository (wird im Ordner infrastructure-bootstrap angelegt)
data "aws_ecr_repository" "app" {
  name = "grocerymate-backend"
}

# Startvorlage: so wird JEDER Server der Gruppe gestartet
resource "aws_launch_template" "app" {
  name_prefix   = "grocerymate-lt-"
  image_id      = data.aws_ssm_parameter.al2023.value
  instance_type = var.instance_type
  key_name      = var.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.app.name
  }

  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.ec2.id]
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 8
      volume_type = "gp3"
      encrypted   = true
    }
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  # Startskript: installiert Docker, holt das fertige Image aus ECR und startet die App
  user_data = base64encode(<<-EOT
    #!/bin/bash
    dnf install -y docker jq postgresql16
    systemctl enable --now docker
    aws ecr get-login-password --region eu-north-1 | docker login --username AWS --password-stdin ${split("/", data.aws_ecr_repository.app.repository_url)[0]}
    JWT=$(aws secretsmanager get-secret-value --region eu-north-1 --secret-id grocerymate/prod/db-credentials --query SecretString --output text | jq -r .jwt_secret)
    docker run -d --name grocery --restart unless-stopped -p 5050:5050 -e DB_SECRET_NAME=grocerymate/prod/db-credentials -e AWS_REGION=eu-north-1 -e PYTHONUNBUFFERED=1 -e JWT_SECRET_KEY="$JWT" ${data.aws_ecr_repository.app.repository_url}:${var.app_image_tag}
  EOT
  )

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "grocerymate-asg-ec2"
    }
  }
}

# Auto Scaling Group: hält 2 Server über 2 AZs am Laufen und ersetzt kranke
resource "aws_autoscaling_group" "app" {
  name                      = "grocerymate-asg"
  min_size                  = 2
  max_size                  = 3
  desired_capacity          = 2
  vpc_zone_identifier       = aws_subnet.public[*].id
  target_group_arns         = [aws_lb_target_group.app.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 600

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  enabled_metrics = ["GroupInServiceInstances", "GroupDesiredCapacity", "GroupTotalInstances"]

  # Server erst starten, wenn Datenbank, Secret, Load-Balancer-Listener und ECR-Recht fertig sind
  depends_on = [aws_secretsmanager_secret_version.db, aws_lb_listener.http, aws_iam_role_policy_attachment.app_ecr]

  # Neue Version: Server nacheinander ersetzen
  instance_refresh {
    strategy = "Rolling"

    preferences {
      min_healthy_percentage = 50
    }
  }

  tag {
    key                 = "Name"
    value               = "grocerymate-asg-ec2"
    propagate_at_launch = true
  }
}