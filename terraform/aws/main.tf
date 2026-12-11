# AWS version of the same deployment. WRITTEN, NOT DEPLOYED.
#
# How each Azure piece maps to AWS:
#   Resource group            -> no direct equivalent; default_tags + names group things
#   App Service plan + Web App -> Elastic Beanstalk application + environment (Node.js 22)
#   Zip deploy (az webapp deploy) -> S3 object + aws_elastic_beanstalk_application_version
#   Log Analytics + App Insights  -> CloudWatch Logs (streamed by Beanstalk) + enhanced health
#   Storage account               -> S3 bucket
#   Managed identity for the app  -> IAM role + instance profile on the EC2 instances
#
# Why Elastic Beanstalk: like App Service, it takes a plain zip of Node code and
# runs it on a managed platform, so app/ deploys unchanged. (App Runner or ECS
# would need a Docker image first.)

locals {
  name = "${var.project}-${var.environment}"
}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

# ---------- Package the app ----------

# Zips ../../app so package.json and server.js sit at the top level of the zip,
# the same layout the Azure zip deploy needs.
data "archive_file" "app" {
  type        = "zip"
  source_dir  = "${path.module}/../../app"
  output_path = "${path.module}/build/app-${var.environment}.zip"
  excludes    = ["test.js", "node_modules"]
}

# ---------- Storage (Azure storage account equivalent) ----------

resource "aws_s3_bucket" "app" {
  # S3 bucket names are global, like Azure storage account names.
  bucket        = "${local.name}-app-${random_string.suffix.result}"
  force_destroy = true # lets terraform destroy empty it first (class project only)

  lifecycle {
    # Same workspace safety check as the Azure resource group.
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match. Run: terraform workspace select ${var.environment}"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "app" {
  bucket                  = aws_s3_bucket.app.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "app_zip" {
  bucket = aws_s3_bucket.app.id
  # The hash in the key makes every code change a new object, so Beanstalk
  # sees a new application version and redeploys.
  key    = "releases/app-${data.archive_file.app.output_md5}.zip"
  source = data.archive_file.app.output_path
  etag   = data.archive_file.app.output_md5
}

# ---------- IAM ----------

# Role the EC2 instances run as (like a managed identity on App Service).
resource "aws_iam_role" "ec2" {
  name = "${local.name}-eb-ec2-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# AWS-managed policy that lets the instance write logs to CloudWatch and read
# the app bundle from S3.
resource "aws_iam_role_policy_attachment" "ec2_web_tier" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkWebTier"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.name}-eb-ec2-profile"
  role = aws_iam_role.ec2.name
}

# Role the Beanstalk service itself uses for health monitoring and platform updates.
resource "aws_iam_role" "service" {
  name = "${local.name}-eb-service-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "elasticbeanstalk.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "service_health" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSElasticBeanstalkEnhancedHealth"
}

resource "aws_iam_role_policy_attachment" "service_updates" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy"
}

# ---------- Elastic Beanstalk (App Service equivalent) ----------

# Finds the newest "Amazon Linux 2023 ... Node.js 22" platform, the same
# runtime as node_version = "22-lts" on Azure.
data "aws_elastic_beanstalk_solution_stack" "node22" {
  most_recent = true
  name_regex  = "^64bit Amazon Linux 2023 (.*) running Node.js 22$"
}

resource "aws_elastic_beanstalk_application" "app" {
  name        = local.name
  description = "QB Interception Odds app (${var.environment})"
}

resource "aws_elastic_beanstalk_application_version" "current" {
  name        = "v-${substr(data.archive_file.app.output_md5, 0, 12)}"
  application = aws_elastic_beanstalk_application.app.name
  bucket      = aws_s3_bucket.app.id
  key         = aws_s3_object.app_zip.key
}

resource "aws_elastic_beanstalk_environment" "env" {
  name                = local.name
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = data.aws_elastic_beanstalk_solution_stack.node22.name
  version_label       = aws_elastic_beanstalk_application_version.current.name
  tier                = "WebServer"

  # --- Compute and scaling ---
  setting {
    namespace = "aws:elasticbeanstalk:environment"
    name      = "EnvironmentType"
    value     = var.environment_type
  }
  setting {
    namespace = "aws:elasticbeanstalk:environment"
    name      = "ServiceRole"
    value     = aws_iam_role.service.name
  }
  setting {
    namespace = "aws:autoscaling:launchconfiguration"
    name      = "IamInstanceProfile"
    value     = aws_iam_instance_profile.ec2.name
  }
  setting {
    namespace = "aws:ec2:instances"
    name      = "InstanceTypes"
    value     = var.instance_type
  }
  setting {
    namespace = "aws:autoscaling:asg"
    name      = "MaxSize"
    value     = var.environment_type == "LoadBalanced" ? var.max_instances : 1
  }

  # --- App settings (same as Azure app_settings) ---
  setting {
    namespace = "aws:elasticbeanstalk:application:environment"
    name      = "ENVIRONMENT"
    value     = var.environment
  }
  setting {
    namespace = "aws:elasticbeanstalk:application:environment"
    name      = "CLOUD_PROVIDER"
    value     = "aws"
  }

  # --- Health and monitoring (App Insights / Log Analytics equivalent) ---
  setting {
    namespace = "aws:elasticbeanstalk:application"
    name      = "Application Healthcheck URL"
    value     = "/health"
  }
  setting {
    namespace = "aws:elasticbeanstalk:healthreporting:system"
    name      = "SystemType"
    value     = "enhanced"
  }
  setting {
    namespace = "aws:elasticbeanstalk:cloudwatch:logs"
    name      = "StreamLogs"
    value     = "true"
  }
  setting {
    namespace = "aws:elasticbeanstalk:cloudwatch:logs"
    name      = "RetentionInDays"
    value     = var.log_retention_days
  }
  setting {
    namespace = "aws:elasticbeanstalk:cloudwatch:logs"
    name      = "DeleteOnTerminate"
    value     = "true"
  }

  # Note: HTTPS. A SingleInstance environment serves plain HTTP on the
  # *.elasticbeanstalk.com URL. Matching Azure's https_only would need
  # LoadBalanced + an ACM certificate on a custom domain (see README gaps).
}
