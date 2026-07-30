# ════════════════════════════════════════════════
# PROPOSTA 5: Híbrido (ECS + Lambda + Batch)
# ════════════════════════════════════════════════
# Ideal para: Maior flexibilidade. Frontends em
# contêineres (ECS), workers leves em Lambda,
# scrapers pesados em Batch, cada serviço no
# ambiente ideal.
# ════════════════════════════════════════════════

provider "aws" {
  region = "us-east-1"
}

locals {
  name_prefix = "hybrid-stack"
  tags = {
    Projeto      = "Plataforma-Dados"
    Proposta     = "Hibrido-ECS-Lambda-Batch"
    GerenciadoPor = "Terraform"
  }
}

# ════════════════════════════════════════════════
# VPC
# ════════════════════════════════════════════════

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"
  name    = "${local.name_prefix}-vpc"
  cidr    = "10.0.0.0/16"
  azs             = ["us-east-1a", "us-east-1b", "us-east-1c"]
  private_subnets = ["10.0.10.0/24", "10.0.11.0/24", "10.0.12.0/24"]
  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  enable_nat_gateway   = true
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = local.tags
}

# ════════════════════════════════════════════════
# IAM (várias roles para cada serviço)
# ════════════════════════════════════════════════

resource "aws_iam_role" "ecs_execution" {
  name = "${local.name_prefix}-ecs-execution"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_exec" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ecs_exec_extra" {
  name = "${local.name_prefix}-ecs-exec-extra"
  role = aws_iam_role.ecs_execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["ssm:GetParameter*", "kms:Decrypt"]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
        Resource = [
          aws_s3_bucket.data.arn,
          "${aws_s3_bucket.data.arn}/*",
          aws_s3_bucket.scraper.arn,
          "${aws_s3_bucket.scraper.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role" "ecs_task" {
  name = "${local.name_prefix}-ecs-task"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "ecs_task_policy" {
  name = "${local.name_prefix}-ecs-task-policy"
  role = aws_iam_role.ecs_task.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "sqs:SendMessage", "sqs:ReceiveMessage",
          "sqs:DeleteMessage", "sqs:GetQueueAttributes"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = [
          "dynamodb:*"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject", "s3:PutObject", "s3:ListBucket"
        ]
        Resource = ["arn:aws:s3:::${local.name_prefix}*", "arn:aws:s3:::${local.name_prefix}*/*"]
      },
      {
        Effect = "Allow"
        Action = [
          "batch:SubmitJob", "batch:DescribeJobs",
          "batch:TerminateJob"
        ]
        Resource = ["*"]
      }
    ]
  })
}

# Lambda role
resource "aws_iam_role" "lambda" {
  name = "${local.name_prefix}-lambda"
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
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_extra" {
  name = "${local.name_prefix}-lambda-extra"
  role = aws_iam_role.lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["ssm:GetParameter*"]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = ["batch:SubmitJob", "batch:DescribeJobs"]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = ["sqs:SendMessage"]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = ["events:PutEvents"]
        Resource = ["*"]
      }
    ]
  })
}

# Batch role
resource "aws_iam_role" "batch_service" {
  name = "${local.name_prefix}-batch-service"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "batch.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "batch_svc" {
  role       = aws_iam_role.batch_service.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBatchServiceRole"
}

resource "aws_iam_role" "batch_ecs" {
  name = "${local.name_prefix}-batch-ecs"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "batch_ecs_role" {
  role       = aws_iam_role.batch_ecs.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"
}

resource "aws_iam_role_policy_attachment" "batch_ecs_ssm" {
  role       = aws_iam_role.batch_ecs.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "batch_ecs" {
  name = "${local.name_prefix}-batch-instance"
  role = aws_iam_role.batch_ecs.name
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

resource "aws_ssm_parameter" "db_password" {
  name  = "/${local.name_prefix}/database/password"
  type  = "SecureString"
  value = var.db_password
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
    lambda_workers_concurrency = 30
    batch_scraper_vcpus        = 4
    batch_scraper_memory       = 8192
    log_level                  = "INFO"
  })
  tags = local.tags
}

# ════════════════════════════════════════════════
# S3 BUCKETS
# ════════════════════════════════════════════════

resource "aws_s3_bucket" "data" {
  bucket = "${local.name_prefix}-data-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "data" })
}
resource "aws_s3_bucket" "scraper" {
  bucket = "${local.name_prefix}-scraper-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "scraper" })
}
resource "aws_s3_bucket" "logs" {
  bucket = "${local.name_prefix}-logs-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "logs" })
}
resource "aws_s3_bucket" "batch_input" {
  bucket = "${local.name_prefix}-batch-input-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "batch-input" })
}
resource "aws_s3_bucket" "batch_output" {
  bucket = "${local.name_prefix}-batch-output-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "batch-output" })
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
resource "random_id" "suffix" { byte_length = 4 }

# ════════════════════════════════════════════════
# RDS AURORA POSTGRESQL
# ════════════════════════════════════════════════

resource "aws_db_subnet_group" "main" {
  name       = "${local.name_prefix}-db-subnet"
  subnet_ids = module.vpc.private_subnets
  tags       = local.tags
}

resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-rds"
  description = "Aurora PostgreSQL"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port = 5432; to_port = 5432; protocol = "tcp"
    security_groups = [aws_security_group.ecs.id, aws_security_group.lambda.id]
  }
  tags = local.tags
}

resource "aws_rds_cluster" "aurora" {
  cluster_identifier  = "${local.name_prefix}-aurora"
  engine              = "aurora-postgresql"
  engine_version      = "16.3"
  database_name       = "appdb"
  master_username     = "appadmin"
  master_password     = var.db_password

  vpc_security_group_ids = [aws_security_group.rds.id]
  db_subnet_group_name   = aws_db_subnet_group.main.name

  serverlessv2_scaling_configuration {
    min_capacity = 0.5
    max_capacity = 32
  }

  backup_retention_period      = 30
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

# ════════════════════════════════════════════════
# SEGURANÇA (ECS + Lambda)
# ════════════════════════════════════════════════

resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-alb"
  description = "ALB"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port = 443; to_port = 443; protocol = "tcp"; cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port = 80; to_port = 80; protocol = "tcp"; cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port = 0; to_port = 0; protocol = "-1"; cidr_blocks = ["0.0.0.0/0"]
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-sg-alb" })
}

resource "aws_security_group" "ecs" {
  name        = "${local.name_prefix}-ecs"
  description = "ECS tasks"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port       = 0; to_port = 65535; protocol = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    from_port = 0; to_port = 0; protocol = "-1"; cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.tags
}

resource "aws_security_group" "lambda" {
  name        = "${local.name_prefix}-lambda"
  description = "Lambda VPC"
  vpc_id      = module.vpc.vpc_id
  egress {
    from_port = 0; to_port = 0; protocol = "-1"; cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.tags
}

# ════════════════════════════════════════════════
# SQS & DYNAMODB
# ════════════════════════════════════════════════

resource "aws_sqs_queue" "worker_lambda" {
  name                        = "${local.name_prefix}-worker-lambda"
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

resource "aws_sqs_queue" "batch_jobs" {
  name = "${local.name_prefix}-batch-jobs"
  tags = local.tags
}

resource "aws_dynamodb_table" "state" {
  name         = "${local.name_prefix}-state"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "pk"; range_key = "sk"
  attribute { name = "pk", type = "S" }
  attribute { name = "sk", type = "S" }
  point_in_time_recovery { enabled = true }
  server_side_encryption { enabled = true }
  tags = local.tags
}

# ════════════════════════════════════════════════
# ECS CLUSTER (Frontends em Fargate)
# ════════════════════════════════════════════════

resource "aws_ecs_cluster" "main" {
  name = "${local.name_prefix}-cluster"
  setting {
    name = "containerInsights"; value = "enabled"
  }
  tags = local.tags
}

resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${local.name_prefix}"
  retention_in_days = 30
  tags              = local.tags
}

# Frontend Admin
resource "aws_ecs_task_definition" "frontend_admin" {
  family                   = "${local.name_prefix}-admin"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"; memory = "1024"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name = "admin"
      image = "${var.ecr_repository_admin}:latest"
      essential = true
      portMappings = [{ containerPort = 3000 }]
      environment = [
        { name = "NODE_ENV", value = "production" },
        { name = "API_URL", value = aws_apigatewayv2_api.http.api_endpoint }
      ]
      secrets = [
        { name = "DB_URL", valueFrom = aws_ssm_parameter.db_url.arn }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group" = aws_cloudwatch_log_group.ecs.name
          "awslogs-region" = "us-east-1"
          "awslogs-stream-prefix" = "admin"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "frontend_admin" {
  name            = "${local.name_prefix}-admin"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.frontend_admin.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  network_configuration {
    subnets = module.vpc.private_subnets
    security_groups = [aws_security_group.ecs.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.admin.arn
    container_name   = "admin"
    container_port   = 3000
  }

  tags = local.tags
}

# Frontend Public
resource "aws_ecs_task_definition" "frontend_public" {
  family                   = "${local.name_prefix}-public"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"; memory = "1024"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name = "public"
      image = "${var.ecr_repository_public}:latest"
      essential = true
      portMappings = [{ containerPort = 3000 }]
      environment = [
        { name = "NODE_ENV", value = "production" },
        { name = "API_URL", value = aws_apigatewayv2_api.http.api_endpoint }
      ]
      secrets = [
        { name = "DB_URL", valueFrom = aws_ssm_parameter.db_url.arn }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group" = aws_cloudwatch_log_group.ecs.name
          "awslogs-region" = "us-east-1"
          "awslogs-stream-prefix" = "public"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "frontend_public" {
  name            = "${local.name_prefix}-public"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.frontend_public.arn
  desired_count   = 3
  launch_type     = "FARGATE"

  network_configuration {
    subnets = module.vpc.private_subnets
    security_groups = [aws_security_group.ecs.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.public.arn
    container_name   = "public"
    container_port   = 3000
  }

  tags = local.tags
}

# ALB
resource "aws_lb" "main" {
  name               = "${local.name_prefix}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.vpc.public_subnets
  enable_deletion_protection = true
  enable_http2       = true

  access_logs {
    bucket = aws_s3_bucket.logs.id; prefix = "alb"; enabled = true
  }
  tags = local.tags
}

resource "aws_lb_target_group" "admin" {
  name = "${local.name_prefix}-tg-admin"; port = 3000; protocol = "HTTP"
  target_type = "ip"; vpc_id = module.vpc.vpc_id
  health_check { path = "/health"; matcher = "200" }
  tags = local.tags
}

resource "aws_lb_target_group" "public" {
  name = "${local.name_prefix}-tg-public"; port = 3000; protocol = "HTTP"
  target_type = "ip"; vpc_id = module.vpc.vpc_id
  health_check { path = "/health"; matcher = "200" }
  tags = local.tags
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port = 443; protocol = "HTTPS"
  ssl_policy = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn = var.certificate_arn
  default_action {
    type = "fixed-response"
    fixed_response { content_type = "text/plain"; message_body = "Not Found"; status_code = "404" }
  }
}

resource "aws_lb_listener_rule" "admin" {
  listener_arn = aws_lb_listener.https.arn; priority = 10
  action { type = "forward"; target_group_arn = aws_lb_target_group.admin.arn }
  condition { host_header { values = ["admin.${var.domain}"] } }
}

resource "aws_lb_listener_rule" "public" {
  listener_arn = aws_lb_listener.https.arn; priority = 20
  action { type = "forward"; target_group_arn = aws_lb_target_group.public.arn }
  condition { host_header { values = ["app.${var.domain}"] } }
}

# ════════════════════════════════════════════════
# LAMBDA (Workers leves)
# ════════════════════════════════════════════════

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name_prefix}"
  retention_in_days = 14
  tags              = local.tags
}

resource "aws_lambda_function" "worker" {
  filename         = "worker.zip"
  function_name    = "${local.name_prefix}-worker"
  role             = aws_iam_role.lambda.arn
  handler          = "worker.handler"
  runtime          = "python3.12"
  timeout          = 300
  memory_size      = 1024
  reserved_concurrent_executions = 30

  vpc_config {
    subnet_ids = module.vpc.private_subnets
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      QUEUE_URL   = aws_sqs_queue.worker_lambda.id
      BUCKET_DATA = aws_s3_bucket.data.bucket
      TABLE_STATE = aws_dynamodb_table.state.name
      DD_SERVICE  = "worker-lambda"
    }
  }

  tags = local.tags
}

resource "aws_lambda_event_source_mapping" "worker_sqs" {
  event_source_arn = aws_sqs_queue.worker_lambda.arn
  function_name    = aws_lambda_function.worker.arn
  batch_size       = 10
}

# Lambda orquestrador que dispara Batch para scrapers pesados
resource "aws_lambda_function" "orchestrator" {
  filename         = "orchestrator.zip"
  function_name    = "${local.name_prefix}-orchestrator"
  role             = aws_iam_role.lambda.arn
  handler          = "orchestrator.handler"
  runtime          = "python3.12"
  timeout          = 120
  memory_size      = 256

  environment {
    variables = {
      BATCH_QUEUE = aws_batch_job_queue.main.arn
      BATCH_JOB   = aws_batch_job_definition.scraper.arn
      BUCKET_INPUT = aws_s3_bucket.batch_input.bucket
      BUCKET_OUTPUT = aws_s3_bucket.batch_output.bucket
    }
  }

  tags = local.tags
}

resource "aws_cloudwatch_event_rule" "orchestrator" {
  name                = "${local.name_prefix}-orchestrator"
  description         = "Trigger orquestrador a cada hora"
  schedule_expression = "rate(1 hour)"
  tags                = local.tags
}

resource "aws_cloudwatch_event_target" "orchestrator" {
  rule = aws_cloudwatch_event_rule.orchestrator.name
  arn  = aws_lambda_function.orchestrator.arn
}

resource "aws_lambda_permission" "orchestrator" {
  statement_id  = "AllowEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.orchestrator.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.orchestrator.arn
}

# ════════════════════════════════════════════════
# API GATEWAY HTTP (Backend API)
# ════════════════════════════════════════════════

resource "aws_apigatewayv2_api" "http" {
  name          = "${local.name_prefix}-api"
  protocol_type = "HTTP"
  cors_configuration {
    allow_origins = ["https://admin.${var.domain}", "https://app.${var.domain}"]
    allow_methods = ["*"]; allow_headers = ["*"]; max_age = 300
  }
  tags = local.tags
}

resource "aws_apigatewayv2_stage" "prod" {
  api_id = aws_apigatewayv2_api.http.id
  name   = "prod"
  auto_deploy = true
  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_gateway.arn
    format = jsonencode({
      requestId = "$context.requestId"; ip = "$context.identity.sourceIp"
      httpMethod = "$context.httpMethod"; status = "$context.status"
    })
  }
  tags = local.tags
}

resource "aws_cloudwatch_log_group" "api_gateway" {
  name              = "/aws/apigateway/${local.name_prefix}"
  retention_in_days = 14
  tags              = local.tags
}

resource "aws_lambda_function" "api" {
  filename         = "api.zip"
  function_name    = "${local.name_prefix}-api"
  role             = aws_iam_role.lambda.arn
  handler          = "api.handler"
  runtime          = "python3.12"
  timeout          = 30
  memory_size      = 512

  vpc_config {
    subnet_ids = module.vpc.private_subnets
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      DB_URL_PARAM = aws_ssm_parameter.db_url.name
      TABLE_NAME   = aws_dynamodb_table.state.name
      DD_SERVICE   = "api"
    }
  }

  tags = local.tags
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id               = aws_apigatewayv2_api.http.id
  integration_type     = "AWS_PROXY"
  integration_uri      = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "any" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "ANY /{proxy+}"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_lambda_permission" "api_permission" {
  statement_id  = "AllowAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}

# ════════════════════════════════════════════════
# AWS BATCH (Scrapers pesados)
# ════════════════════════════════════════════════

resource "aws_batch_compute_environment" "main" {
  compute_environment_name = "${local.name_prefix}-batch-env"
  service_role            = aws_iam_role.batch_service.arn
  type                    = "MANAGED"

  compute_resources {
    type           = "SPOT"
    min_vcpus      = 0
    max_vcpus      = 256
    desired_vcpus  = 0
    instance_type  = ["c5.xlarge", "c5.2xlarge", "r5.xlarge"]
    subnet_ids     = module.vpc.private_subnets
    security_group_ids = [aws_security_group.ecs.id]
    instance_role  = aws_iam_instance_profile.batch_ecs.arn

    tags = local.tags
  }

  tags = local.tags
}

resource "aws_batch_job_queue" "main" {
  name     = "${local.name_prefix}-batch-queue"
  state    = "ENABLED"
  priority = 10
  compute_environment_order {
    order               = 1
    compute_environment = aws_batch_compute_environment.main.arn
  }
}

resource "aws_batch_job_definition" "scraper" {
  name = "${local.name_prefix}-batch-scraper"
  type = "container"

  container_properties = jsonencode({
    image = var.ecr_repository_scraper
    vcpus = 2
    memory = 4096
    executionRoleArn = aws_iam_role.batch_ecs.arn
    environment = [
      { name = "S3_INPUT", value = aws_s3_bucket.batch_input.bucket },
      { name = "S3_OUTPUT", value = aws_s3_bucket.batch_output.bucket },
      { name = "DB_URL_PARAM", value = aws_ssm_parameter.db_url.name }
    ]
    linuxParameters = {
      initProcessEnabled = true
    }
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group" = aws_cloudwatch_log_group.ecs.name
        "awslogs-region" = "us-east-1"
        "awslogs-stream-prefix" = "batch-scraper"
      }
    }
  })

  tags = local.tags
}

resource "aws_batch_job_definition" "heavy_worker" {
  name = "${local.name_prefix}-batch-heavy-worker"
  type = "container"

  container_properties = jsonencode({
    image = var.ecr_repository_worker
    vcpus = 4
    memory = 8192
    executionRoleArn = aws_iam_role.batch_ecs.arn
    environment = [
      { name = "DB_URL_PARAM", value = aws_ssm_parameter.db_url.name },
      { name = "S3_BUCKET", value = aws_s3_bucket.data.bucket }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group" = aws_cloudwatch_log_group.ecs.name
        "awslogs-region" = "us-east-1"
        "awslogs-stream-prefix" = "batch-heavy"
      }
    }
  })

  tags = local.tags
}

# ════════════════════════════════════════════════
# CLOUDWATCH
# ════════════════════════════════════════════════

resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "${local.name_prefix}-lambda-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Errors"; namespace = "AWS/Lambda"
  period = 300; statistic = "Sum"; threshold = 10
  alarm_actions = [aws_sns_topic.alerts.arn]
  dimensions = { FunctionName = aws_lambda_function.worker.function_name }
  tags = local.tags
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

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.name_prefix}-dashboard"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric"
        properties = {
          metrics = [
            ["AWS/ECS", "CPUUtilization", { stat = "Average" }],
            ["AWS/Lambda", "Invocations", { stat = "Sum" }],
            ["AWS/Batch", "PendingJobs", { stat = "Sum" }]
          ]
          period = 300; region = "us-east-1"; title = "Cross-Service Overview"
        }
      }
    ]
  })
}

# ════════════════════════════════════════════════
# AUTO SCALING (ECS)
# ════════════════════════════════════════════════

resource "aws_appautoscaling_target" "frontend_public" {
  max_capacity       = 10
  min_capacity       = 3
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.frontend_public.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}

resource "aws_appautoscaling_policy" "frontend_public_cpu" {
  name               = "${local.name_prefix}-frontend-cpu"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.frontend_public.resource_id
  scalable_dimension = aws_appautoscaling_target.frontend_public.scalable_dimension
  service_namespace  = aws_appautoscaling_target.frontend_public.service_namespace
  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    target_value = 70
  }
}

# ════════════════════════════════════════════════
# OUTPUTS
# ════════════════════════════════════════════════

output "alb_dns" {
  value = aws_lb.main.dns_name
}

output "api_endpoint" {
  value = aws_apigatewayv2_api.http.api_endpoint
}

output "rds_endpoint" {
  value = aws_rds_cluster.aurora.endpoint
}

output "worker_queue_url" {
  value = aws_sqs_queue.worker_lambda.id
}

output "batch_queue_arn" {
  value = aws_batch_job_queue.main.arn
}

output "lambda_functions" {
  value = {
    worker       = aws_lambda_function.worker.function_name
    api          = aws_lambda_function.api.function_name
    orchestrator = aws_lambda_function.orchestrator.function_name
  }
}

output "ssm_prefix" {
  value = "/${local.name_prefix}/"
}

output "s3_buckets" {
  value = {
    data   = aws_s3_bucket.data.bucket
    scraper = aws_s3_bucket.scraper.bucket
    batch_input  = aws_s3_bucket.batch_input.bucket
    batch_output = aws_s3_bucket.batch_output.bucket
  }
}
