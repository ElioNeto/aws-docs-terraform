# ════════════════════════════════════════════════
# PROPOSTA 4: EC2 + ASG (Tradicional)
# ════════════════════════════════════════════════
# Ideal para: Equipes com expertise em servidores,
# migrações lift-and-shift, máximo controle sobre 
# SO, performance previsível, custos fixos.
# ════════════════════════════════════════════════

provider "aws" {
  region = "us-east-1"
}

locals {
  name_prefix = "ec2-stack"
  vpc_cidr    = "10.0.0.0/16"
  azs         = ["us-east-1a", "us-east-1b", "us-east-1c"]
  tags = {
    Projeto      = "Plataforma-Dados"
    Proposta     = "EC2-Tradicional"
    GerenciadoPor = "Terraform"
  }
}

# ════════════════════════════════════════════════
# VPC
# ════════════════════════════════════════════════

module "vpc" {
  source = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name = "${local.name_prefix}-vpc"
  cidr = local.vpc_cidr

  azs             = local.azs
  private_subnets = [for i in range(3) : cidrsubnet(local.vpc_cidr, 4, i + 10)]
  public_subnets  = [for i in range(3) : cidrsubnet(local.vpc_cidr, 4, i)]

  enable_nat_gateway     = true
  single_nat_gateway     = false
  enable_dns_hostnames   = true

  tags = local.tags
}

# ════════════════════════════════════════════════
# IAM
# ════════════════════════════════════════════════

resource "aws_iam_role" "ec2_role" {
  name = "${local.name_prefix}-ec2-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "${local.name_prefix}-ec2-profile"
  role = aws_iam_role.ec2_role.name
}

resource "aws_iam_policy" "ec2_policy" {
  name = "${local.name_prefix}-ec2-policy"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter*",
          "ssm:DescribeParameters",
          "ssm:PutParameter"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
        Resource = [
          "arn:aws:s3:::${local.name_prefix}*",
          "arn:aws:s3:::${local.name_prefix}*/*"
        ]
      },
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
          "secretsmanager:GetSecretValue"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeTags",
          "ec2:DescribeInstances",
          "autoscaling:DescribeAutoScalingInstances"
        ]
        Resource = ["*"]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ec2_policy_attach" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = aws_iam_policy.ec2_policy.arn
}

resource "aws_iam_role_policy_attachment" "ec2_ssm" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "ec2_cloudwatch" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# ════════════════════════════════════════════════
# SSM PARAMETER STORE
# ════════════════════════════════════════════════

resource "aws_ssm_parameter" "db_url" {
  name  = "/${local.name_prefix}/database/url"
  type  = "SecureString"
  value = "postgresql://appadmin:${var.db_password}@${aws_db_instance.postgres.endpoint}/appdb"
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
    workers_count      = 10
    worker_instances   = 5
    scraper_instances  = 2
    grafana_version    = "11.0"
    log_level          = "INFO"
  })
  tags = local.tags
}

# ════════════════════════════════════════════════
# SECURITY GROUPS
# ════════════════════════════════════════════════

resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-alb"
  description = "ALB public"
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

resource "aws_security_group" "ec2" {
  name        = "${local.name_prefix}-ec2"
  description = "EC2 instances"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port       = 0; to_port = 65535; protocol = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  ingress {
    from_port = 22; to_port = 22; protocol = "tcp"
    cidr_blocks = [module.vpc.vpc_cidr_block]
  }
  ingress {
    from_port = 3000; to_port = 3000; protocol = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  ingress {
    from_port = 9090; to_port = 9090; protocol = "tcp"
    cidr_blocks = [module.vpc.vpc_cidr_block]
  }
  egress {
    from_port = 0; to_port = 0; protocol = "-1"; cidr_blocks = ["0.0.0.0/0"]
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-sg-ec2" })
}

resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-rds"
  description = "RDS PostgreSQL"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port = 5432; to_port = 5432; protocol = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }
  tags = merge(local.tags, { Name = "${local.name_prefix}-sg-rds" })
}

# ════════════════════════════════════════════════
# S3
# ════════════════════════════════════════════════

resource "aws_s3_bucket" "data" {
  bucket = "${local.name_prefix}-data-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-data" })
}
resource "aws_s3_bucket" "scraper" {
  bucket = "${local.name_prefix}-scraper-${random_id.suffix.hex}"
  tags   = merge(local.tags, { Name = "${local.name_prefix}-scraper" })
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
resource "random_id" "suffix" { byte_length = 4 }

# ════════════════════════════════════════════════
# RDS POSTGRESQL
# ════════════════════════════════════════════════

resource "aws_db_subnet_group" "main" {
  name       = "${local.name_prefix}-db-subnet"
  subnet_ids = module.vpc.private_subnets
  tags       = local.tags
}

resource "aws_db_instance" "postgres" {
  identifier     = "${local.name_prefix}-postgres"
  engine         = "postgres"
  engine_version = "16.3"
  instance_class = "db.r6g.2xlarge"

  db_name  = "appdb"
  username = "appadmin"
  password = var.db_password

  allocated_storage     = 500
  storage_type          = "gp3"
  storage_encrypted     = true
  iops                  = 12000

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  multi_az               = true
  backup_retention_period = 30

  performance_insights_enabled    = true
  performance_insights_retention_period = 7
  enabled_cloudwatch_logs_exports = ["postgresql"]

  deletion_protection = true

  tags = merge(local.tags, { Name = "${local.name_prefix}-postgres" })
}

# ════════════════════════════════════════════════
# SQS & DYNAMODB
# ════════════════════════════════════════════════

resource "aws_sqs_queue" "worker" {
  name                        = "${local.name_prefix}-worker"
  message_retention_seconds  = 345600
  receive_wait_time_seconds  = 10
  visibility_timeout_seconds = 900
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })
  tags = local.tags
}

resource "aws_sqs_queue" "dlq" {
  name = "${local.name_prefix}-dlq"
  tags = local.tags
}

resource "aws_sqs_queue" "scraper" {
  name = "${local.name_prefix}-scraper"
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
# LAUNCH TEMPLATES
# ════════════════════════════════════════════════

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-*-kernel-6.1-x86_64"]
  }
}

# Frontend Admin
resource "aws_launch_template" "frontend_admin" {
  name_prefix   = "${local.name_prefix}-admin-"
  image_id      = data.aws_ami.amazon_linux.id
  instance_type = "t3.large"
  key_name      = var.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_profile.name
  }

  vpc_security_group_ids = [aws_security_group.ec2.id]

  user_data = base64encode(templatefile("${path.module}/userdata_frontend.sh", {
    APP_NAME    = "admin"
    NODE_ENV    = "production"
    SSM_DB_URL  = aws_ssm_parameter.db_url.name
    DD_API_KEY  = aws_ssm_parameter.datadog_api_key.name
  }))

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 30
      volume_type = "gp3"
      encrypted   = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.tags, { Name = "${local.name_prefix}-frontend-admin" })
  }
}

# Frontend Public
resource "aws_launch_template" "frontend_public" {
  name_prefix   = "${local.name_prefix}-public-"
  image_id      = data.aws_ami.amazon_linux.id
  instance_type = "t3.large"
  key_name      = var.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_profile.name
  }

  vpc_security_group_ids = [aws_security_group.ec2.id]

  user_data = base64encode(templatefile("${path.module}/userdata_frontend.sh", {
    APP_NAME    = "public"
    NODE_ENV    = "production"
    SSM_DB_URL  = aws_ssm_parameter.db_url.name
    DD_API_KEY  = aws_ssm_parameter.datadog_api_key.name
  }))

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 30
      volume_type = "gp3"
      encrypted   = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.tags, { Name = "${local.name_prefix}-frontend-public" })
  }
}

# Python Workers
resource "aws_launch_template" "worker" {
  name_prefix   = "${local.name_prefix}-worker-"
  image_id      = data.aws_ami.amazon_linux.id
  instance_type = "c5.2xlarge"
  key_name      = var.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_profile.name
  }

  vpc_security_group_ids = [aws_security_group.ec2.id]

  user_data = base64encode(templatefile("${path.module}/userdata_worker.sh", {
    WORKER_COUNT = 10
    SSM_DB_URL   = aws_ssm_parameter.db_url.name
    QUEUE_URL    = aws_sqs_queue.worker.id
    S3_BUCKET    = aws_s3_bucket.data.bucket
    DD_API_KEY   = aws_ssm_parameter.datadog_api_key.name
  }))

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 50
      volume_type = "gp3"
      encrypted   = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.tags, { Name = "${local.name_prefix}-worker" })
  }
}

# Scrapers
resource "aws_launch_template" "scraper" {
  name_prefix   = "${local.name_prefix}-scraper-"
  image_id      = data.aws_ami.amazon_linux.id
  instance_type = "c5.xlarge"
  key_name      = var.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_profile.name
  }

  vpc_security_group_ids = [aws_security_group.ec2.id]

  user_data = base64encode(templatefile("${path.module}/userdata_scraper.sh", {
    SSM_DB_URL   = aws_ssm_parameter.db_url.name
    QUEUE_URL    = aws_sqs_queue.scraper.id
    S3_BUCKET    = aws_s3_bucket.scraper.bucket
    TARGETS      = "https://api1.example.com,https://api2.example.com"
  }))

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 30
      volume_type = "gp3"
      encrypted   = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.tags, { Name = "${local.name_prefix}-scraper" })
  }
}

# ════════════════════════════════════════════════
# AUTO SCALING GROUPS
# ════════════════════════════════════════════════

resource "aws_autoscaling_group" "frontend_admin" {
  name               = "${local.name_prefix}-asg-admin"
  vpc_zone_identifier = module.vpc.private_subnets
  target_group_arns  = [aws_lb_target_group.admin.arn]
  health_check_type  = "ELB"
  health_check_grace_period = 300

  min_size         = 2
  max_size         = 6
  desired_capacity = 2

  launch_template {
    id      = aws_launch_template.frontend_admin.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${local.name_prefix}-asg-admin"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_group" "frontend_public" {
  name               = "${local.name_prefix}-asg-public"
  vpc_zone_identifier = module.vpc.private_subnets
  target_group_arns  = [aws_lb_target_group.public.arn]
  health_check_type  = "ELB"
  health_check_grace_period = 300

  min_size         = 3
  max_size         = 10
  desired_capacity = 3

  launch_template {
    id      = aws_launch_template.frontend_public.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${local.name_prefix}-asg-public"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_group" "worker" {
  name               = "${local.name_prefix}-asg-worker"
  vpc_zone_identifier = module.vpc.private_subnets
  health_check_type  = "EC2"
  health_check_grace_period = 120

  min_size         = 5
  max_size         = 20
  desired_capacity = 5

  launch_template {
    id      = aws_launch_template.worker.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${local.name_prefix}-asg-worker"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_group" "scraper" {
  name               = "${local.name_prefix}-asg-scraper"
  vpc_zone_identifier = module.vpc.private_subnets
  health_check_type  = "EC2"

  min_size         = 2
  max_size         = 6
  desired_capacity = 2

  launch_template {
    id      = aws_launch_template.scraper.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${local.name_prefix}-asg-scraper"
    propagate_at_launch = true
  }
}

# Scaling Policies
resource "aws_autoscaling_policy" "worker_cpu" {
  name                   = "${local.name_prefix}-worker-cpu"
  autoscaling_group_name = aws_autoscaling_group.worker.name
  policy_type            = "TargetTrackingScaling"
  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 70
  }
}

resource "aws_autoscaling_policy" "frontend_public_cpu" {
  name                   = "${local.name_prefix}-public-cpu"
  autoscaling_group_name = aws_autoscaling_group.frontend_public.name
  policy_type            = "TargetTrackingScaling"
  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 70
  }
}

# Scheduled Scaling
resource "aws_autoscaling_schedule" "worker_night" {
  scheduled_action_name  = "scale-down-night"
  autoscaling_group_name = aws_autoscaling_group.worker.name
  min_size              = 3
  max_size              = 10
  desired_capacity      = 3
  recurrence            = "0 22 * * *"
}

resource "aws_autoscaling_schedule" "worker_morning" {
  scheduled_action_name  = "scale-up-morning"
  autoscaling_group_name = aws_autoscaling_group.worker.name
  min_size              = 5
  max_size              = 20
  desired_capacity      = 5
  recurrence            = "0 6 * * *"
}

# ════════════════════════════════════════════════
# LOAD BALANCER
# ════════════════════════════════════════════════

resource "aws_lb" "main" {
  name                       = "${local.name_prefix}-alb"
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = module.vpc.public_subnets
  enable_deletion_protection = true
  enable_http2               = true
  idle_timeout               = 60

  access_logs {
    bucket  = aws_s3_bucket.logs.id
    prefix  = "alb"
    enabled = true
  }

  tags = local.tags
}

resource "aws_lb_target_group" "admin" {
  name     = "${local.name_prefix}-tg-admin"
  port     = 3000
  protocol = "HTTP"
  vpc_id   = module.vpc.vpc_id
  health_check { path = "/health"; matcher = "200" }
  tags = local.tags
}

resource "aws_lb_target_group" "public" {
  name     = "${local.name_prefix}-tg-public"
  port     = 3000
  protocol = "HTTP"
  vpc_id   = module.vpc.vpc_id
  health_check { path = "/health"; matcher = "200" }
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
  action { type = "forward"; target_group_arn = aws_lb_target_group.admin.arn }
  condition { host_header { values = ["admin.${var.domain}"] } }
}

resource "aws_lb_listener_rule" "public" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20
  action { type = "forward"; target_group_arn = aws_lb_target_group.public.arn }
  condition { host_header { values = ["app.${var.domain}"] } }
}

# ════════════════════════════════════════════════
# GRAFANA (EC2 gerenciado)
# ════════════════════════════════════════════════

resource "aws_instance" "grafana" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = "t3.large"
  subnet_id              = module.vpc.private_subnets[0]
  key_name               = var.key_name
  iam_instance_profile   = aws_iam_instance_profile.ec2_profile.name
  vpc_security_group_ids = [aws_security_group.ec2.id]

  user_data = base64encode(templatefile("${path.module}/userdata_grafana.sh", {
    GRAFANA_VERSION = "11.0.0"
    ADMIN_PASSWORD  = var.grafana_admin_password
    DD_API_KEY      = aws_ssm_parameter.datadog_api_key.name
  }))

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(local.tags, { Name = "${local.name_prefix}-grafana" })
}

# ════════════════════════════════════════════════
# CLOUDWATCH
# ════════════════════════════════════════════════

resource "aws_cloudwatch_metric_alarm" "asg_cpu" {
  alarm_name          = "${local.name_prefix}-asg-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = 85
  alarm_actions       = [aws_autoscaling_policy.worker_cpu.arn, aws_sns_topic.alerts.arn]
  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.worker.name
  }
  tags = local.tags
}

resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "${local.name_prefix}-rds-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 75
  alarm_actions       = [aws_sns_topic.alerts.arn]
  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgres.identifier
  }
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
            ["AWS/EC2", "CPUUtilization", { stat = "Average" }],
            ["AWS/EC2", "NetworkIn", { stat = "Sum" }]
          ]
          period = 300; region = "us-east-1"; title = "EC2 Resources"
        }
      },
      {
        type = "metric"
        properties = {
          metrics = [
            ["AWS/SQS", "ApproximateNumberOfMessagesVisible"]
          ]
          period = 60; region = "us-east-1"; title = "Queue Depth"
        }
      }
    ]
  })
}

# ════════════════════════════════════════════════
# OUTPUTS
# ════════════════════════════════════════════════

output "alb_dns" {
  value = aws_lb.main.dns_name
}

output "rds_endpoint" {
  value = aws_db_instance.postgres.endpoint
}

output "worker_queue_url" {
  value = aws_sqs_queue.worker.id
}

output "asg_names" {
  value = {
    admin  = aws_autoscaling_group.frontend_admin.name
    public = aws_autoscaling_group.frontend_public.name
    worker = aws_autoscaling_group.worker.name
    scraper = aws_autoscaling_group.scraper.name
  }
}

output "ssm_prefix" {
  value = "/${local.name_prefix}/"
}

output "grafana_instance_id" {
  value = aws_instance.grafana.id
}

output "ssh_command" {
  value = "aws ssm start-session --target ${aws_instance.grafana.id}"
}
