# ---------------------------------------------------------------------------
# Denial of wallet
# ---------------------------------------------------------------------------
#
# There is no API here, no database, no login and no form. Nothing to inject
# into and nothing to steal. The one attack that actually applies to a static
# site is running up the bill: loop requests until CloudFront leaves the free
# tier, and keep going.
#
# The monthly budget in budget.tf is the wrong instrument for that. It fires at
# 80% of a monthly figure, which on a fast enough spike means it reports the
# damage rather than interrupting it. Cost Anomaly Detection compares each day
# against the account's own learned pattern and mails on the day it diverges.
# It is free, which is the other reason it is here and a WAF is not.
#
# Cost Explorer is a global service reached through us-east-1.
# ---------------------------------------------------------------------------

# AWS permits exactly one DIMENSIONAL/SERVICE monitor per account and creates
# Default-Services-Monitor itself the first time Cost Explorer is opened. So
# this adopts an existing monitor when its ARN is supplied and creates one only
# when the account has none. Creating unconditionally fails with "Limit exceeded
# on dimensional spend monitor creation", which is an unhelpful way of saying
# the thing you want already exists.
resource "aws_ce_anomaly_monitor" "services" {
  count    = var.anomaly_monitor_arn == "" ? 1 : 0
  provider = aws.us_east_1

  name              = "${local.name}-service-anomalies"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
}

locals {
  anomaly_monitor_arn = coalesce(
    var.anomaly_monitor_arn,
    one(aws_ce_anomaly_monitor.services[*].arn),
  )
}

# IMMEDIATE delivery only accepts an SNS subscriber. EMAIL subscribers are
# limited to DAILY and WEEKLY, which is the same digest the AWS-created default
# subscription already sends. So the topic is not ceremony: it is the only way
# to be told on the day.
#
# Cost Anomaly Detection publishes from us-east-1 and requires the topic to be
# there too, regardless of where anything else in this stack lives.
resource "aws_sns_topic" "alerts" {
  provider = aws.us_east_1

  name = "${local.name}-alerts"
}

# Email subscriptions arrive unconfirmed. AWS sends a confirmation link and the
# subscription delivers nothing until it is clicked, so a green apply here does
# not yet mean a working alert.
resource "aws_sns_topic_subscription" "alerts_email" {
  provider = aws.us_east_1

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.budget_alert_email
}

data "aws_iam_policy_document" "alerts_topic" {
  statement {
    sid       = "AllowCostAnomalyDetectionPublish"
    effect    = "Allow"
    actions   = ["SNS:Publish"]
    resources = [aws_sns_topic.alerts.arn]

    principals {
      type        = "Service"
      identifiers = ["costalerts.amazonaws.com"]
    }

    # Scope to this account, so the topic cannot be published to on behalf of
    # someone else's anomaly monitor.
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_sns_topic_policy" "alerts" {
  provider = aws.us_east_1

  arn    = aws_sns_topic.alerts.arn
  policy = data.aws_iam_policy_document.alerts_topic.json
}

# The AWS-created default subscription is DAILY with no absolute threshold.
# This one sits alongside it rather than replacing it: IMMEDIATE, and tied to a
# figure that means something on an account whose steady state is one cent.
resource "aws_ce_anomaly_subscription" "alerts" {
  provider = aws.us_east_1

  name = "${local.name}-anomaly-alerts"

  # IMMEDIATE fires as soon as an anomaly is detected rather than batching into
  # a digest. On an account whose steady state is one cent a month, a daily
  # digest is a day too late.
  frequency        = "IMMEDIATE"
  monitor_arn_list = [local.anomaly_monitor_arn]

  subscriber {
    type    = "SNS"
    address = aws_sns_topic.alerts.arn
  }

  depends_on = [aws_sns_topic_policy.alerts]

  # Absolute impact rather than percentage. Against a near-zero baseline any
  # real charge is an enormous percentage, so a percentage rule would either
  # fire constantly or need a threshold too high to be useful.
  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      match_options = ["GREATER_THAN_OR_EQUAL"]
      values        = [tostring(var.anomaly_alert_usd)]
    }
  }
}
