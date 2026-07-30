# ════════════════════════════════════════════════
# PROPOSTA 1: ECS Fargate (Serverless Containers)
# ════════════════════════════════════════════════
# Ideal para: Equipes que querem contêineres sem
# gerenciar servidores. Escala automática, baixa
# sobrecarga operacional.
# ════════════════════════════════════════════════

provider "aws" {
  region = "us-east-1"
}

locals {
  name_prefix = "fargate-stack"
  vpc_cidr    = "10.0.0.0/16"
  azs         = ["us-east-1a", "us-east-1b", "us-east-1c"]
  tags = {
    Projeto      = "Plataforma-Dados"
    Proposta     = "Fargate"
    GerenciadoPor = "Terraform"
  }
}

# ════════════════════════════════════════════════
# VPC E NETWORKING
# ════════════════════════════════════════════════

resource "aws_vpc" "main" {
  cidr_block           = local.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = merge(local.tags, { Name = "${local.name_prefix}-vpc" })
}

resource "aws_subnet" "public" {
  count                   = 3
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 4, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true
  tags = merge(local.tags, { Name = "${local.name_prefix}-public-${count.index}" })
}

resource "aws_subnet" "private" {
  count             = 3
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(local.vpc_cidr, 4, count.index + 10)
  availability_zone = local.azs[count.index]
  tags = merge(local.tags, { Name = "${local.name_prefix}-private-${count.index}" })
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags   = merge(local.tags, { Name = "${local.name_prefix}-igw" })
}

resource "aws_eip" "nat" {
  domain = "vpc"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-nat-eip" })
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id
  tags          = merge(local.tags, { Name = "${local.name_prefix}-nat" })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-rt-public" })
}

resource "aws_route_table_association" "public" {
  count          = 3
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-rt-private" })
}

resource "aws_route_table_association" "private" {
  count          = 3
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# ════════════════════════════════════════════════
# SEGURANÇA
# ════════════════════════════════════════════════

resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-alb"
  description = "ALB public access"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-sg-alb" })
}

resource "aws_security_group" "ecs_tasks" {
  name        = "${local.name_prefix}-ecs"
  description = "ECS tasks internal"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 0
    to_port         = 65535
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-sg-ecs" })
}

resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-rds"
  description = "RDS PostgreSQL access"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs_tasks.id]
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-sg-rds" })
}

# ════════════════════════════════════════════════
# IAM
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

resource "aws_iam_role_policy_attachment" "ecs_execution_policy" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ecs_execution_extra" {
  name = "${local.name_prefix}-ecs-execution-extra"
  role = aws_iam_role.ecs_execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter*",
          "ssm:DescribeParameters",
          "kms:Decrypt"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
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
          "secretsmanager:GetSecretValue"
        ]
        Resource = ["*"]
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
          "sqs:SendMessage",
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = [aws_sqs_queue.worker_queue.arn]
      },
      {
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:Query",
          "dynamodb:Scan"
        ]
        Resource = [aws_dynamodb_table.state.arn]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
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
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = ["*"]
      }
    ]
  })
}

# ════════════════════════════════════════════════
# SSM PARAMETER STORE
# ════════════════════════════════════════════════

resource "aws_ssm_parameter" "db_url" {
  name  = "/${local.name_prefix}/database/url"
  type  = "SecureString"
  value = "postgresql://${aws_db_instance.postgres.username}:${var.db_password}@${aws_db_instance.postgres.endpoint}/${aws_db_instance.postgres.db_name}"

  tags = local.tags
}

resource "aws_ssm_parameter" "db_password" {
  name  = "/${local.name_prefix}/database/password"
  type  = "SecureString"
  value = var.db_password

  tags = local.tags
}

resource "aws_ssm_parameter" "datadog_api_key" {
  name  = "/${local.name_prefix}/datadog/api-key"
  type  = "SecureString"
  value = var.datadog_api_key

  tags = local.tags
}

resource "aws_ssm_parameter" "app_config" {
  name  = "/${local.name_prefix}/app/config"
  type  = "String"
  value = jsonencode({
    workers_count = 10
    scraper_interval_minutes = 15
    max_retries   = 3
    log_level     = "INFO"
  })

  tags = local.tags
}

resource "aws_ssm_parameter" "scraper_targets" {
  name  = "/${local.name_prefix}/scraper/targets"
  type  = "StringList"
  value = "https://api.exemplo1.com,https://api.exemplo2.com,https://api.exemplo3.com"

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
  bucket = "${local.name_prefix}-admin-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-admin" })
}

resource "aws_s3_bucket" "frontend_public" {
  bucket = "${local.name_prefix}-public-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-public" })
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
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "random_id" "suffix" {
  byte_length = 4
}

# ════════════════════════════════════════════════
# RDS POSTGRESQL
# ════════════════════════════════════════════════

resource "aws_db_subnet_group" "main" {
  name       = "${local.name_prefix}-db-subnet"
  subnet_ids = aws_subnet.private[*].id
  tags       = merge(local.tags, { Name = "${local.name_prefix}-db-subnet" })
}

resource "aws_db_instance" "postgres" {
  identifier     = "${local.name_prefix}-postgres"
  engine         = "postgres"
  engine_version = "16.3"
  instance_class = "db.r6g.large"

  db_name  = "appdb"
  username = "appadmin"
  password = var.db_password

  allocated_storage     = 200
  storage_type          = "gp3"
  storage_encrypted     = true
  iops                  = 3000

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  multi_az               = true
  backup_retention_period = 30
  backup_window          = "03:00-04:00"
  maintenance_window     = "Mon:04:00-Mon:05:00"
  auto_minor_version_upgrade = true

  performance_insights_enabled    = true
  performance_insights_retention_period = 7
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  deletion_protection = true
  skip_final_snapshot = false
  final_snapshot_identifier = "${local.name_prefix}-final-${formatdate("YYYY-MM-DD-hhmm", timestamp())}"

  tags = merge(local.tags, { Name = "${local.name_prefix}-postgres" })
}

# ════════════════════════════════════════════════
# SQS E DYNAMODB
# ════════════════════════════════════════════════

resource "aws_sqs_queue" "worker_queue" {
  name                        = "${local.name_prefix}-worker-queue"
  delay_seconds              = 0
  max_message_size           = 262144
  message_retention_seconds  = 345600
  receive_wait_time_seconds  = 10
  visibility_timeout_seconds = 900

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.worker_dlq.arn
    maxReceiveCount     = 3
  })

  tags = local.tags
}

resource "aws_sqs_queue" "worker_dlq" {
  name = "${local.name_prefix}-worker-dlq"
  message_retention_seconds = 1209600
  tags = local.tags
}

resource "aws_sqs_queue" "scraper_queue" {
  name = "${local.name_prefix}-scraper-queue"
  tags = local.tags
}

resource "aws_dynamodb_table" "state" {
  name         = "${local.name_prefix}-worker-state"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "pk"
  range_key    = "sk"

  attribute {
    name = "pk"
    type = "S"
  }
  attribute {
    name = "sk"
    type = "S"
  }

  point_in_time_recovery { enabled = true }
  server_side_encryption { enabled = true }

  tags = local.tags
}

# ════════════════════════════════════════════════
# ECS CLUSTER E SERVIÇOS
# ════════════════════════════════════════════════

resource "aws_ecs_cluster" "main" {
  name = "${local.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  tags = local.tags
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name = aws_ecs_cluster.main.name
  capacity_providers = ["FARGATE", "FARGATE_SPOT"]
  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${local.name_prefix}"
  retention_in_days = 30
  tags              = local.tags
}

# --- Frontend Admin (React) ---
resource "aws_ecs_task_definition" "frontend_admin" {
  family                   = "${local.name_prefix}-frontend-admin"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "frontend-admin"
      image     = "${var.ecr_repository_admin}:latest"
      essential = true
      portMappings = [{ containerPort = 3000, protocol = "tcp" }]
      environment = [
        { name = "NODE_ENV", value = "production" },
        { name = "API_URL",  value = "https://api.${var.domain}" },
        { name = "DD_SERVICE", value = "frontend-admin" }
      ]
      secrets = [
        { name = "DB_URL", valueFrom = aws_ssm_parameter.db_url.arn }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
          "awslogs-region"        = "us-east-1"
          "awslogs-stream-prefix" = "frontend-admin"
        }
      }
      dockerLabels = {
        "com.datadoghq.ad.logs" = "[{\"source\": \"react\", \"service\": \"frontend-admin\"}]"
      }
    }
  ])
}

resource "aws_ecs_service" "frontend_admin" {
  name            = "${local.name_prefix}-frontend-admin"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.frontend_admin.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.frontend_admin.arn
    container_name   = "frontend-admin"
    container_port   = 3000
  }

  capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }

  deployment_controller { type = "ECS" }

  service_connect_configuration {
    enabled   = true
    namespace = local.name_prefix
    service {
      client_alias {
        port     = 3000
        dns_name = "frontend-admin"
      }
      port_name = "frontend-admin"
    }
  }

  tags = local.tags
}

# --- Frontend Public (React) ---
resource "aws_ecs_task_definition" "frontend_public" {
  family                   = "${local.name_prefix}-frontend-public"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "frontend-public"
      image     = "${var.ecr_repository_public}:latest"
      essential = true
      portMappings = [{ containerPort = 3000, protocol = "tcp" }]
      environment = [
        { name = "NODE_ENV", value = "production" },
        { name = "API_URL",  value = "https://api.${var.domain}" },
        { name = "DD_SERVICE", value = "frontend-public" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
          "awslogs-region"        = "us-east-1"
          "awslogs-stream-prefix" = "frontend-public"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "frontend_public" {
  name            = "${local.name_prefix}-frontend-public"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.frontend_public.arn
  desired_count   = 3
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.frontend_public.arn
    container_name   = "frontend-public"
    container_port   = 3000
  }

  service_connect_configuration {
    enabled   = true
    namespace = local.name_prefix
    service {
      client_alias {
        port     = 3000
        dns_name = "frontend-public"
      }
      port_name = "frontend-public"
    }
  }

  tags = local.tags
}

# --- Python Workers (10 instâncias) ---
resource "aws_ecs_task_definition" "worker" {
  family                   = "${local.name_prefix}-worker"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "1024"
  memory                   = "2048"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "worker"
      image     = "${var.ecr_repository_worker}:latest"
      essential = true
      command   = ["python", "worker.py"]
      environment = [
        { name = "PYTHONUNBUFFERED", value = "1" },
        { name = "DD_SERVICE",      value = "python-worker" },
        { name = "DD_ENV",          value = "production" },
        { name = "QUEUE_URL",       value = aws_sqs_queue.worker_queue.id },
        { name = "S3_BUCKET_DATA",  value = aws_s3_bucket.data.bucket },
        { name = "S3_BUCKET_SCRAPER", value = aws_s3_bucket.scraper_output.bucket }
      ]
      secrets = [
        { name = "DB_URL",      valueFrom = aws_ssm_parameter.db_url.arn },
        { name = "DD_API_KEY",  valueFrom = aws_ssm_parameter.datadog_api_key.arn }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
          "awslogs-region"        = "us-east-1"
          "awslogs-stream-prefix" = "worker"
        }
      }
      linuxParameters = {
        initProcessEnabled = true
      }
    }
  ])

  tags = local.tags
}

resource "aws_ecs_service" "worker" {
  name            = "${local.name_prefix}-worker"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.worker.arn
  desired_count   = 10
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false
  }

  service_connect_configuration {
    enabled   = true
    namespace = local.name_prefix
  }

  tags = local.tags
}

# --- Scrapers ---
resource "aws_ecs_task_definition" "scraper" {
  family                   = "${local.name_prefix}-scraper"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "1024"
  memory                   = "2048"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "scraper"
      image     = "${var.ecr_repository_scraper}:latest"
      essential = true
      command   = ["python", "scraper.py"]
      environment = [
        { name = "PYTHONUNBUFFERED", value = "1" },
        { name = "DD_SERVICE",      value = "scraper" },
        { name = "QUEUE_URL",       value = aws_sqs_queue.scraper_queue.id },
        { name = "S3_BUCKET_OUTPUT", value = aws_s3_bucket.scraper_output.bucket }
      ]
      secrets = [
        { name = "DD_API_KEY", valueFrom = aws_ssm_parameter.datadog_api_key.arn }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
          "awslogs-region"        = "us-east-1"
          "awslogs-stream-prefix" = "scraper"
        }
      }
    }
  ])

  tags = local.tags
}

resource "aws_ecs_service" "scraper" {
  name            = "${local.name_prefix}-scraper"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.scraper.arn
  desired_count   = 3
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false
  }

  tags = local.tags
}

# ════════════════════════════════════════════════
# LOAD BALANCER
# ════════════════════════════════════════════════

resource "aws_lb" "main" {
  name               = "${local.name_prefix}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  enable_deletion_protection = true
  enable_http2               = true
  idle_timeout               = 60

  access_logs {
    bucket  = aws_s3_bucket.logs.id
    prefix  = "alb"
    enabled = true
  }

  tags = merge(local.tags, { Name = "${local.name_prefix}-alb" })
}

resource "aws_lb_target_group" "frontend_admin" {
  name        = "${local.name_prefix}-tg-admin"
  port        = 3000
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = aws_vpc.main.id

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    path                = "/health"
    matcher             = "200"
  }

  tags = local.tags
}

resource "aws_lb_target_group" "frontend_public" {
  name        = "${local.name_prefix}-tg-public"
  port        = 3000
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = aws_vpc.main.id

  health_check {
    path    = "/health"
    matcher = "200"
  }

  tags = local.tags
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Not Found"
      status_code  = "404"
    }
  }
}

resource "aws_lb_listener_rule" "admin" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend_admin.arn
  }

  condition {
    host_header { values = ["admin.${var.domain}"] }
  }
}

resource "aws_lb_listener_rule" "public" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend_public.arn
  }

  condition {
    host_header { values = ["app.${var.domain}"] }
  }
}

# ════════════════════════════════════════════════
# AUTO SCALING
# ════════════════════════════════════════════════

resource "aws_appautoscaling_target" "worker" {
  max_capacity       = 50
  min_capacity       = 10
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.worker.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}

resource "aws_appautoscaling_policy" "worker_cpu" {
  name               = "${local.name_prefix}-worker-cpu"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.worker.resource_id
  scalable_dimension = aws_appautoscaling_target.worker.scalable_dimension
  service_namespace  = aws_appautoscaling_target.worker.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    target_value = 70
  }
}

resource "aws_appautoscaling_policy" "worker_memory" {
  name               = "${local.name_prefix}-worker-memory"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.worker.resource_id
  scalable_dimension = aws_appautoscaling_target.worker.scalable_dimension
  service_namespace  = aws_appautoscaling_target.worker.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageMemoryUtilization"
    }
    target_value = 80
  }
}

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
# OBSERVABILITY: CLOUDWATCH + DATADOG
# ════════════════════════════════════════════════

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.name_prefix}-dashboard"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric"
        properties = {
          metrics = [
            ["AWS/ECS", "CPUUtilization", { stat = "Average" }],
            ["AWS/ECS", "MemoryUtilization", { stat = "Average" }]
          ]
          period = 300
          stat   = "Average"
          region = "us-east-1"
          title  = "ECS Cluster Resources"
        }
      },
      {
        type = "metric"
        properties = {
          metrics = [
            ["AWS/SQS", "ApproximateNumberOfMessagesVisible", { label = "Queue Depth" }],
            ["AWS/SQS", "ApproximateNumberOfMessagesNotVisible", { label = "In Flight" }]
          ]
          period = 60
          stat   = "Sum"
          region = "us-east-1"
          title  = "SQS Queue Metrics"
        }
      },
      {
        type = "metric"
        properties = {
          metrics = [
            ["AWS/RDS", "DatabaseConnections", { stat = "Average" }],
            ["AWS/RDS", "CPUUtilization", { stat = "Average" }]
          ]
          period = 300
          region = "us-east-1"
          title  = "RDS PostgreSQL"
        }
      }
    ]
  })
}

resource "aws_cloudwatch_metric_alarm" "sqs_depth" {
  alarm_name          = "${local.name_prefix}-sqs-depth"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Sum"
  threshold           = 10000
  alarm_description   = "Worker queue depth > 10k messages"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  dimensions = {
    QueueName = aws_sqs_queue.worker_queue.name
  }
}

resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "${local.name_prefix}-rds-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_actions       = [aws_sns_topic.alerts.arn]
  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgres.identifier
  }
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

# Datadog integration via Lambda forwarder (opcional)
resource "aws_lambda_function" "datadog_forwarder" {
  count = var.datadog_api_key != "" ? 1 : 0

  filename         = "datadog-forwarder.zip"
  function_name    = "${local.name_prefix}-datadog-forwarder"
  role             = aws_iam_role.lambda_datadog[0].arn
  handler          = "index.handler"
  runtime          = "python3.12"
  timeout          = 120

  environment {
    variables = {
      DD_API_KEY_SECRET_ARN = aws_ssm_parameter.datadog_api_key.arn
      DD_SITE               = var.datadog_site
    }
  }

  tags = local.tags
}

resource "aws_iam_role" "lambda_datadog" {
  count = var.datadog_api_key != "" ? 1 : 0
  name  = "${local.name_prefix}-datadog-forwarder"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

# ════════════════════════════════════════════════
# OUTPUTS
# ════════════════════════════════════════════════

output "alb_dns" {
  value = aws_lb.main.dns_name
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "rds_endpoint" {
  value = aws_db_instance.postgres.endpoint
}

output "worker_queue_url" {
  value = aws_sqs_queue.worker_queue.id
}

output "ssm_prefix" {
  value = "/${local.name_prefix}/"
}

output "s3_buckets" {
  value = {
    data         = aws_s3_bucket.data.bucket
    scraper      = aws_s3_bucket.scraper_output.bucket
    admin_front  = aws_s3_bucket.frontend_admin.bucket
    public_front = aws_s3_bucket.frontend_public.bucket
    logs         = aws_s3_bucket.logs.bucket
  }
}
