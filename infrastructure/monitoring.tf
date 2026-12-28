data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# 1) Log-Gruppe mit Aufbewahrungsfrist
resource "aws_cloudwatch_log_group" "grocerymate" {
  name              = "/aws/grocerymate/application"
  retention_in_days = 30
}

# 2) SNS-Topic und E-Mail-Abonnement
resource "aws_sns_topic" "critical_alerts" {
  name = "grocerymate-critical-alerts-topic"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.critical_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# 3) Nur CloudWatch-Alarme aus diesem Konto und dieser Region dürfen veröffentlichen
resource "aws_sns_topic_policy" "critical_alerts" {
  arn = aws_sns_topic.critical_alerts.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowCloudWatchAlarms"
      Effect    = "Allow"
      Principal = { Service = "cloudwatch.amazonaws.com" }
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.critical_alerts.arn
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        ArnLike      = { "aws:SourceArn" = "arn:aws:cloudwatch:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:alarm:*" }
      }
    }]
  })
}

# 4) Aus Fehlerzeilen im Log eine eigene Metrik machen
resource "aws_cloudwatch_log_metric_filter" "application_errors" {
  name           = "grocerymate-application-errors"
  log_group_name = aws_cloudwatch_log_group.grocerymate.name
  pattern        = "ERROR"

  metric_transformation {
    name          = "ApplicationErrorCount"
    namespace     = "GroceryMate/AppMetrics"
    value         = "1"
    default_value = "0"
  }
}

# 5) Alarm: hohe CPU (2 von 2 Zeiträumen à 5 Minuten)
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "grocerymate-cpu-high"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { AutoScalingGroupName = aws_autoscaling_group.app.name }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = 80
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  ok_actions          = [aws_sns_topic.critical_alerts.arn]
}

# 6) Alarm: 5xx-Fehler der Targets
resource "aws_cloudwatch_metric_alarm" "target_5xx" {
  alarm_name          = "grocerymate-target-5xx"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  dimensions          = { LoadBalancer = aws_lb.app.arn_suffix, TargetGroup = aws_lb_target_group.app.arn_suffix }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  ok_actions          = [aws_sns_topic.critical_alerts.arn]
}

# 7) Alarm: ungesunde Hosts
resource "aws_cloudwatch_metric_alarm" "unhealthy_hosts" {
  alarm_name          = "grocerymate-unhealthy-hosts"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  dimensions          = { LoadBalancer = aws_lb.app.arn_suffix, TargetGroup = aws_lb_target_group.app.arn_suffix }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  ok_actions          = [aws_sns_topic.critical_alerts.arn]
}

# 8) Alarm: Anwendungsfehler aus der eigenen Metrik
resource "aws_cloudwatch_metric_alarm" "app_errors" {
  alarm_name          = "grocerymate-application-errors"
  namespace           = "GroceryMate/AppMetrics"
  metric_name         = "ApplicationErrorCount"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  ok_actions          = [aws_sns_topic.critical_alerts.arn]
}

# 9) Dashboard: Läuft GroceryMate gesund, und wo suche ich, wenn nicht?
resource "aws_cloudwatch_dashboard" "grocerymate" {
  dashboard_name = "grocerymate-health"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          title   = "EC2: CPU (%)", region = data.aws_region.current.region, stat = "Average", period = 300
          metrics = [["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", aws_autoscaling_group.app.name]]
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          title   = "Auto Scaling Group: Server im Dienst", region = data.aws_region.current.region, stat = "Average", period = 60
          metrics = [["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", aws_autoscaling_group.app.name]]
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 12, height = 6
        properties = {
          title = "Load Balancer: Anfragen und 5xx-Fehler", region = data.aws_region.current.region, stat = "Sum", period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.app.arn_suffix],
            ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", "LoadBalancer", aws_lb.app.arn_suffix],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", aws_lb.app.arn_suffix, "TargetGroup", aws_lb_target_group.app.arn_suffix]
          ]
        }
      },
      {
        type = "metric", x = 12, y = 6, width = 12, height = 6
        properties = {
          title = "Target Group: gesunde und ungesunde Hosts", region = data.aws_region.current.region, stat = "Maximum", period = 60
          metrics = [
            ["AWS/ApplicationELB", "HealthyHostCount", "LoadBalancer", aws_lb.app.arn_suffix, "TargetGroup", aws_lb_target_group.app.arn_suffix],
            ["AWS/ApplicationELB", "UnHealthyHostCount", "LoadBalancer", aws_lb.app.arn_suffix, "TargetGroup", aws_lb_target_group.app.arn_suffix]
          ]
        }
      },
      {
        type = "metric", x = 0, y = 12, width = 12, height = 6
        properties = {
          title   = "RDS: Datenbankverbindungen", region = data.aws_region.current.region, stat = "Average", period = 300
          metrics = [["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", aws_db_instance.main.identifier]]
        }
      },
      {
        type = "metric", x = 12, y = 12, width = 12, height = 6
        properties = {
          title   = "Anwendungsfehler (aus den Logs)", region = data.aws_region.current.region, stat = "Sum", period = 300
          metrics = [["GroceryMate/AppMetrics", "ApplicationErrorCount"]]
        }
      }
    ]
  })
}

# 10) Rechte der EC2-Rolle: Logs schreiben und Agent-Metriken senden
resource "aws_iam_role_policy" "app_monitoring" {
  name = "grocerymate-monitoring-access"
  role = aws_iam_role.app.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.grocerymate.arn}:*"
      },
      {
        Effect    = "Allow"
        Action    = ["cloudwatch:PutMetricData"]
        Resource  = "*"
        Condition = { StringEquals = { "cloudwatch:namespace" = "CWAgent" } }
      }
    ]
  })
}