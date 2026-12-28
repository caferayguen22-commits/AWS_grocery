data "aws_iam_policy_document" "deploy_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "${local.repo_sub}:ref:refs/heads/main",
        "${local.repo_sub}:environment:production",
      ]
    }
  }
}

resource "aws_iam_role" "deploy" {
  name               = "grocerymate-github-deploy"
  assume_role_policy = data.aws_iam_policy_document.deploy_trust.json
}

data "aws_iam_policy_document" "deploy" {
  statement {
    sid = "GroceryMateDienste"
    actions = [
      "ec2:*", "elasticloadbalancing:*", "autoscaling:*", "rds:*", "s3:*",
      "secretsmanager:*", "ssm:*", "cloudwatch:*", "logs:*", "sns:*",
      "cloudfront:*", "backup:*", "backup-storage:*", "ecr:*",
      "kms:DescribeKey", "kms:ListAliases", "kms:CreateGrant",
      "kms:RetireGrant", "kms:GenerateDataKey", "kms:Decrypt",
      "iam:Get*", "iam:List*", "iam:CreateServiceLinkedRole",
    ]
    resources = ["*"]
  }

  statement {
    sid     = "NurUnsereRollen"
    actions = ["iam:*"]
    resources = [
      "arn:aws:iam::*:role/grocerymate-app-role",
      "arn:aws:iam::*:role/grocerymate-backup-role",
      "arn:aws:iam::*:instance-profile/grocerymate-app-profile",
    ]
  }
}

resource "aws_iam_role_policy" "deploy" {
  name   = "grocerymate-deploy"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.deploy.json
}

output "deploy_role_arn" {
  value = aws_iam_role.deploy.arn
}