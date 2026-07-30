# ════════════════════════════════════════════════
# PROPOSTA 3: Serverless (Lambda + API Gateway)
# ════════════════════════════════════════════════
# Ideal para: Equipes que querem zero gerenciamento
# de servidores, pagamento por execução, e máxima
# elasticidade. Workers como funções Lambda.
# ════════════════════════════════════════════════

provider "aws" {
  region = "us-east-1"
}

locals {
  name_prefix = "serverless-stack"
  tags = {
    Projeto      = "Plataforma-Dados"
    Proposta     = "Serverless"
    GerenciadoPor = "Terraform"
  }
}

# ════════════════════════════════════════════════
# VPC (para RDS e Lambda em VPC)
# ════════════════════════════════════════════════

module "vpc" {
  source = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name = "${local.name_prefix}-vpc"
  cidr = "10.0.0.0/16"

  azs             = ["us-east-1a", "us-east-1b", "us-east-1c"]
  private_subnets = ["10.0.10.0/24", "10.0.11.0/24", "10.0.12.0/24"]
  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]

  enable_nat_gateway   = true
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = local.tags
}

# ════════════════════════════════════════════════
# IAM
# ════════════════════════════════════════════════

resource "aws_iam_role" "lambda_execution" {
  name = "${local.name_prefix}-lambda-exec"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "lambda_vpc" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_iam_role_policy" "lambda_policy" {
  name = "${local.name_prefix}-lambda-policy"
  role = aws_iam_role.lambda_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter*",
          "ssm:DescribeParameters"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject", "s3:PutObject", "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.data.arn,
          "${aws_s3_bucket.data.arn}/*",
          aws_s3_bucket.scraper_output.arn,
          "${aws_s3_bucket.scraper_output.arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage", "sqs:DeleteMessage",
          "sqs:GetQueueAttributes", "sqs:ChangeMessageVisibility",
          "sqs:SendMessage"
        ]
        Resource = [aws_sqs_queue.worker_queue.arn]
      },
      {
        Effect = "Allow"
        Action = [
          "dynamodb:*"
        ]
        Resource = [aws_dynamodb_table.state.arn]
      },
      {
        Effect = "Allow"
        Action = [
          "sns:Publish"
        ]
        Resource = [aws_sns_topic.alerts.arn]
      }
    ]
  })
}

resource "aws_iam_role" "api_gateway" {
  name = "${local.name_prefix}-apigw"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "apigateway.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "apigw_cloudwatch" {
  name = "${local.name_prefix}-apigw-logs"
  role = aws_iam_role.api_gateway.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = ["*"]
    }]
  })
}

# ════════════════════════════════════════════════
# SSM PARAMETER STORE
# ════════════════════════════════════════════════

resource "aws_ssm_parameter" "db_url" {
  name  = "/${local.name_prefix}/database/url"
  type  = "SecureString"
  value = "postgresql://appadmin:${var.db_password}@${aws_rds_cluster.aurora.endpoint}/appdb"
  tags  = local.tags
}

resource "aws_ssm_parameter" "datadog_api_key" {
  name  = "/${local.name_prefix}/datadog/api-key"
  type  = "SecureString"
  value = var.datadog_api_key
  tags  = local.tags
}

resource "aws_ssm_parameter" "app_config" {
  name = "/${local.name_prefix}/app/config"
  type = "String"
  value = jsonencode({
    workers_concurrency = 50
    scraper_cron        = "*/15 * * * *"
    log_level           = "INFO"
    queue_batch_size    = 10
  })
  tags = local.tags
}

# ════════════════════════════════════════════════
# S3 BUCKETS
# ════════════════════════════════════════════════

resource "aws_s3_bucket" "data" {
  bucket = "${local.name_prefix}-data-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-data" })
}

resource "aws_s3_bucket" "scraper_output" {
  bucket = "${local.name_prefix}-scraper-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-scraper" })
}

resource "aws_s3_bucket" "frontend_admin" {
  bucket        = "${local.name_prefix}-admin-${random_id.suffix.hex}"
  force_destroy = true
  tags          = merge(local.tags, { Name = "${local.name_prefix}-admin" })
}

resource "aws_s3_bucket" "frontend_public" {
  bucket        = "${local.name_prefix}-public-${random_id.suffix.hex}"
  force_destroy = true
  tags          = merge(local.tags, { Name = "${local.name_prefix}-public" })
}

resource "aws_s3_bucket" "logs" {
  bucket = "${local.name_prefix}-logs-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-logs" })
}

resource "aws_s3_bucket_versioning" "data" {
  bucket = aws_s3_bucket.data.id
  versioning_configuration { status = "Enabled" }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "data" {
  bucket = aws_s3_bucket.data.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "admin" {
  bucket = aws_s3_bucket.frontend_admin.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_website_configuration" "admin" {
  bucket = aws_s3_bucket.frontend_admin.id
  index_document { suffix = "index.html" }
  error_document { key = "index.html" }
}

resource "aws_s3_bucket_public_access_block" "public" {
  bucket = aws_s3_bucket.frontend_public.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_website_configuration" "public" {
  bucket = aws_s3_bucket.frontend_public.id
  index_document { suffix = "index.html" }
  error_document { key = "index.html" }
}

resource "random_id" "suffix" { byte_length = 4 }

# ════════════════════════════════════════════════
# RDS AURORA POSTGRESQL (SERVERLESS V2)
# ════════════════════════════════════════════════

resource "aws_rds_cluster" "aurora" {
  cluster_identifier  = "${local.name_prefix}-aurora"
  engine              = "aurora-postgresql"
  engine_version      = "16.3"
  engine_mode         = "provisioned"
  database_name       = "appdb"
  master_username     = "appadmin"
  master_password     = var.db_password

  vpc_security_group_ids = [aws_security_group.rds.id]
  db_subnet_group_name   = aws_db_subnet_group.main.name

  serverlessv2_scaling_configuration {
    min_capacity = 0.5
    max_capacity = 64
  }

  backup_retention_period      = 30
  preferred_backup_window      = "03:00-04:00"
  preferred_maintenance_window = "Mon:04:00-Mon:05:00"
  storage_encrypted            = true
  deletion_protection          = true

  enabled_cloudwatch_logs_exports = ["postgresql"]

  tags = local.tags
}

resource "aws_rds_cluster_instance" "writer" {
  identifier         = "${local.name_prefix}-writer"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.serverless"
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
}

resource "aws_rds_cluster_instance" "reader" {
  count              = 1
  identifier         = "${local.name_prefix}-reader-${count.index}"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.serverless"
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
}

resource "aws_db_subnet_group" "main" {
  name       = "${local.name_prefix}-db-subnet"
  subnet_ids = module.vpc.private_subnets
  tags       = local.tags
}

resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-rds"
  description = "RDS Aurora"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.lambda.id]
  }
  tags = local.tags
}

resource "aws_security_group" "lambda" {
  name        = "${local.name_prefix}-lambda"
  description = "Lambda VPC"
  vpc_id      = module.vpc.vpc_id
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.tags
}

# ════════════════════════════════════════════════
# SQS & DYNAMODB
# ════════════════════════════════════════════════

resource "aws_sqs_queue" "worker_queue" {
  name                        = "${local.name_prefix}-worker"
  delay_seconds              = 0
  message_retention_seconds  = 345600
  receive_wait_time_seconds  = 20
  visibility_timeout_seconds = 300
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })
  tags = local.tags
}

resource "aws_sqs_queue" "dlq" {
  name = "${local.name_prefix}-dlq"
  message_retention_seconds = 1209600
  tags = local.tags
}

resource "aws_sqs_queue" "scraper_queue" {
  name = "${local.name_prefix}-scraper"
  tags = local.tags
}

resource "aws_sqs_queue" "scheduled_queue" {
  name = "${local.name_prefix}-scheduled"
  tags = local.tags
}

resource "aws_dynamodb_table" "state" {
  name         = "${local.name_prefix}-state"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "pk"
  range_key    = "sk"

  attribute { name = "pk", type = "S" }
  attribute { name = "sk", type = "S" }

  point_in_time_recovery { enabled = true }
  server_side_encryption { enabled = true }

  tags = local.tags
}

# ════════════════════════════════════════════════
# LAMBDA FUNCTIONS
# ════════════════════════════════════════════════

# --- Worker Lambda (10 instâncias concorrentes via reserva) ---
resource "aws_lambda_function" "worker" {
  filename         = "worker.zip"
  function_name    = "${local.name_prefix}-worker"
  role             = aws_iam_role.lambda_execution.arn
  handler          = "worker.handler"
  runtime          = "python3.12"
  timeout          = 300
  memory_size      = 1024
  reserved_concurrent_executions = 50

  vpc_config {
    subnet_ids         = module.vpc.private_subnets
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      PYTHONUNBUFFERED  = "1"
      DD_SERVICE        = "python-worker"
      DD_ENV            = "production"
      QUEUE_URL         = aws_sqs_queue.worker_queue.id
      TABLE_STATE       = aws_dynamodb_table.state.name
      BUCKET_DATA       = aws_s3_bucket.data.bucket
      BUCKET_SCRAPER    = aws_s3_bucket.scraper_output.bucket
      SSM_CONFIG_PATH   = aws_ssm_parameter.app_config.name
      LOG_LEVEL         = "INFO"
    }
  }

  ephemeral_storage { size = 2048 }

  tracing_config {
    mode = "Active"
  }

  tags = local.tags
}

resource "aws_lambda_event_source_mapping" "worker_sqs" {
  event_source_arn = aws_sqs_queue.worker_queue.arn
  function_name    = aws_lambda_function.worker.arn
  batch_size       = 10
  maximum_batching_window_in_seconds = 30
}

# --- Scraper Lambda ---
resource "aws_lambda_function" "scraper" {
  filename         = "scraper.zip"
  function_name    = "${local.name_prefix}-scraper"
  role             = aws_iam_role.lambda_execution.arn
  handler          = "scraper.handler"
  runtime          = "python3.12"
  timeout          = 180
  memory_size      = 512
  reserved_concurrent_executions = 20

  vpc_config {
    subnet_ids         = module.vpc.private_subnets
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      QUEUE_URL    = aws_sqs_queue.scraper_queue.id
      BUCKET_OUTPUT = aws_s3_bucket.scraper_output.bucket
      DD_SERVICE   = "scraper"
    }
  }

  tags = local.tags
}

resource "aws_lambda_event_source_mapping" "scraper_sqs" {
  event_source_arn = aws_sqs_queue.scraper_queue.arn
  function_name    = aws_lambda_function.scraper.arn
  batch_size       = 5
}

# --- Scheduled Tasks (EventBridge -> Lambda) ---
resource "aws_lambda_function" "scheduler" {
  filename         = "scheduler.zip"
  function_name    = "${local.name_prefix}-scheduler"
  role             = aws_iam_role.lambda_execution.arn
  handler          = "scheduler.handler"
  runtime          = "python3.12"
  timeout          = 60
  memory_size      = 256

  environment {
    variables = {
      WORKER_QUEUE   = aws_sqs_queue.worker_queue.id
      SCRAPER_QUEUE  = aws_sqs_queue.scraper_queue.id
      TARGETS_PARAM  = aws_ssm_parameter.app_config.name
    }
  }

  tags = local.tags
}

resource "aws_cloudwatch_event_rule" "scheduler" {
  name                = "${local.name_prefix}-scheduler"
  description         = "Executa scheduler a cada 15 minutos"
  schedule_expression = "rate(15 minutes)"
  tags                = local.tags
}

resource "aws_cloudwatch_event_target" "scheduler" {
  rule = aws_cloudwatch_event_rule.scheduler.name
  arn  = aws_lambda_function.scheduler.arn
}

resource "aws_lambda_permission" "scheduler" {
  statement_id   = "AllowEventBridge"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.scheduler.function_name
  principal      = "events.amazonaws.com"
  source_arn     = aws_cloudwatch_event_rule.scheduler.arn
}

# ════════════════════════════════════════════════
# API GATEWAY HTTP (Backend API)
# ════════════════════════════════════════════════

resource "aws_apigatewayv2_api" "http_api" {
  name          = "${local.name_prefix}-api"
  protocol_type = "HTTP"
  description   = "Backend HTTP API for frontends"

  cors_configuration {
    allow_origins = ["https://admin.${var.domain}", "https://app.${var.domain}"]
    allow_methods = ["GET", "POST", "PUT", "DELETE", "PATCH"]
    allow_headers = ["*"]
    max_age       = 300
  }

  tags = local.tags
}

resource "aws_apigatewayv2_stage" "prod" {
  api_id      = aws_apigatewayv2_api.http_api.id
  name        = "prod"
  auto_deploy = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_gateway.arn
    format = jsonencode({
      requestId      = "$context.requestId"
      ip             = "$context.identity.sourceIp"
      requestTime    = "$context.requestTime"
      httpMethod     = "$context.httpMethod"
      routeKey       = "$context.routeKey"
      status         = "$context.status"
      responseLength = "$context.responseLength"
    })
  }

  tags = local.tags
}

resource "aws_cloudwatch_log_group" "api_gateway" {
  name              = "/aws/apigateway/${local.name_prefix}"
  retention_in_days = 14
  tags              = local.tags
}

# Rotas da API
resource "aws_apigatewayv2_integration" "lambda" {
  api_id               = aws_apigatewayv2_api.http_api.id
  integration_type     = "AWS_PROXY"
  integration_uri      = aws_lambda_function.api_handler.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "any" {
  api_id    = aws_apigatewayv2_api.http_api.id
  route_key = "ANY /{proxy+}"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api_handler.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http_api.execution_arn}/*/*"
}

resource "aws_lambda_function" "api_handler" {
  filename         = "api_handler.zip"
  function_name    = "${local.name_prefix}-api-handler"
  role             = aws_iam_role.lambda_execution.arn
  handler          = "api.handler"
  runtime          = "python3.12"
  timeout          = 30
  memory_size      = 512

  vpc_config {
    subnet_ids         = module.vpc.private_subnets
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      DB_URL     = aws_ssm_parameter.db_url.name
      TABLE_NAME = aws_dynamodb_table.state.name
      QUEUE_URL  = aws_sqs_queue.worker_queue.id
      DD_SERVICE = "api-handler"
    }
  }

  tags = local.tags
}

# ════════════════════════════════════════════════
# CLOUDFRONT (Frontends via S3)
# ════════════════════════════════════════════════

resource "aws_cloudfront_distribution" "admin" {
  enabled     = true
  price_class = "PriceClass_100"

  origin {
    domain_name = aws_s3_bucket_website_configuration.admin.website_endpoint
    origin_id   = "S3-Admin"
    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-Admin"
    viewer_protocol_policy = "redirect-to-https"
    default_ttl = 3600
    max_ttl     = 86400
    forwarded_values {
      query_string = false
      cookies { forward = "none" }
    }
  }

  default_root_object = "index.html"
  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  viewer_certificate {
    acm_certificate_arn      = var.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  aliases = ["admin.${var.domain}"]

  tags = local.tags
}

resource "aws_cloudfront_distribution" "public" {
  enabled     = true
  price_class = "PriceClass_100"

  origin {
    domain_name = aws_s3_bucket_website_configuration.public.website_endpoint
    origin_id   = "S3-Public"
    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-Public"
    viewer_protocol_policy = "redirect-to-https"
    default_ttl = 3600
    max_ttl     = 86400
    forwarded_values {
      query_string = false
      cookies { forward = "none" }
    }
  }

  default_root_object = "index.html"
  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  viewer_certificate {
    acm_certificate_arn      = var.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  aliases = ["app.${var.domain}"]

  tags = local.tags
}

# ════════════════════════════════════════════════
# CLOUDWATCH + OBSERVABILITY
# ════════════════════════════════════════════════

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name_prefix}"
  retention_in_days = 30
  tags              = local.tags
}

resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "${local.name_prefix}-lambda-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    FunctionName = aws_lambda_function.worker.function_name
  }

  tags = local.tags
}

resource "aws_cloudwatch_metric_alarm" "sqs_depth" {
  alarm_name          = "${local.name_prefix}-sqs-depth"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Sum"
  threshold           = 5000
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    QueueName = aws_sqs_queue.worker_queue.name
  }

  tags = local.tags
}

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.name_prefix}-dashboard"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric"
        properties = {
          metrics = [
            ["AWS/Lambda", "Invocations", { stat = "Sum" }],
            ["AWS/Lambda", "Errors", { stat = "Sum" }],
            ["AWS/Lambda", "Duration", { stat = "Average" }]
          ]
          period = 300
          region = "us-east-1"
          title  = "Lambda Metrics"
        }
      },
      {
        type = "metric"
        properties = {
          metrics = [
            ["AWS/SQS", "ApproximateNumberOfMessagesVisible", { label = "Queue" }],
            ["AWS/SQS", "NumberOfMessagesDeleted", { label = "Processed" }]
          ]
          period = 60
          region = "us-east-1"
          title  = "SQS Worker Queue"
        }
      }
    ]
  })
}

resource "aws_sns_topic" "alerts" {
  name = "${local.name_prefix}-alerts"
  tags = local.tags
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Datadog Forwarder
resource "aws_lambda_function" "datadog_forwarder" {
  count = var.datadog_api_key != "" ? 1 : 0

  filename      = "datadog-forwarder.zip"
  function_name = "${local.name_prefix}-dd-forwarder"
  role          = aws_iam_role.lambda_execution.arn
  handler       = "index.handler"
  runtime       = "python3.12"
  timeout       = 120

  environment {
    variables = {
      DD_API_KEY_SECRET_ARN = aws_ssm_parameter.datadog_api_key.arn
      DD_SITE               = var.datadog_site
    }
  }

  tags = local.tags
}

resource "aws_lambda_permission" "dd_forwarder_logs" {
  count         = var.datadog_api_key != "" ? 1 : 0
  statement_id  = "AllowCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.datadog_forwarder[0].function_name
  principal     = "logs.amazonaws.com"
}

# ════════════════════════════════════════════════
# OUTPUTS
# ════════════════════════════════════════════════

output "api_endpoint" {
  value = aws_apigatewayv2_api.http_api.api_endpoint
}

output "cloudfront_admin" {
  value = "https://admin.${var.domain}"
}

output "cloudfront_public" {
  value = "https://app.${var.domain}"
}

output "rds_endpoint" {
  value = aws_rds_cluster.aurora.endpoint
}

output "worker_queue_url" {
  value = aws_sqs_queue.worker_queue.id
}

output "ssm_prefix" {
  value = "/${local.name_prefix}/"
}

output "lambda_functions" {
  value = {
    worker   = aws_lambda_function.worker.function_name
    scraper  = aws_lambda_function.scraper.function_name
    api      = aws_lambda_function.api_handler.function_name
    scheduler = aws_lambda_function.scheduler.function_name
  }
}

output "s3_buckets" {
  value = {
    data         = aws_s3_bucket.data.bucket
    scraper      = aws_s3_bucket.scraper_output.bucket
    admin_front  = aws_s3_bucket.frontend_admin.bucket
    public_front = aws_s3_bucket.frontend_public.bucket
  }
}
