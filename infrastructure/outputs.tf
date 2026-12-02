output "asg_name" {
  description = "Name der Auto Scaling Group"
  value       = aws_autoscaling_group.app.name
}

output "alb_dns_name" {
  description = "DNS-Name des Load Balancers (im Browser: http://<dns-name>)"
  value       = aws_lb.app.dns_name
}

output "server_ips_command" {
  description = "Befehl, der Server-ID, öffentliche IP und AZ der laufenden Server zeigt"
  value       = "aws ec2 describe-instances --region eu-north-1 --filters Name=tag:aws:autoscaling:groupName,Values=${aws_autoscaling_group.app.name} Name=instance-state-name,Values=running --query 'Reservations[].Instances[].[InstanceId,PublicIpAddress,Placement.AvailabilityZone]' --output text"
}
