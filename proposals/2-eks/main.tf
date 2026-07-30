# ════════════════════════════════════════════════
# PROPOSTA 2: EKS Kubernetes
# ════════════════════════════════════════════════
# Ideal para: Equipes que querem portabilidade,
# ecossistema Kubernetes, GitOps, e escalabilidade
# máxima com Karpenter + Fargate.
# ════════════════════════════════════════════════

provider "aws" {
  region = "us-east-1"
}

locals {
  name_prefix = "eks-stack"
  vpc_cidr    = "10.0.0.0/16"
  azs         = ["us-east-1a", "us-east-1b", "us-east-1c"]
  tags = {
    Projeto      = "Plataforma-Dados"
    Proposta     = "EKS"
    GerenciadoPor = "Terraform"
  }
}

# ════════════════════════════════════════════════
# VPC - MÓDULO OFICIAL
# ════════════════════════════════════════════════

module "vpc" {
  source = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name = "${local.name_prefix}-vpc"
  cidr = local.vpc_cidr

  azs             = local.azs
  private_subnets = [for i, az in local.azs : cidrsubnet(local.vpc_cidr, 4, i + 10)]
  public_subnets  = [for i, az in local.azs : cidrsubnet(local.vpc_cidr, 4, i)]

  enable_nat_gateway     = true
  single_nat_gateway     = false
  enable_dns_hostnames   = true
  enable_dns_support     = true

  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }

  tags = local.tags
}

# ════════════════════════════════════════════════
# IAM - EKS
# ════════════════════════════════════════════════

resource "aws_iam_role" "eks_cluster" {
  name = "${local.name_prefix}-cluster"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_iam_role_policy_attachment" "eks_service_policy" {
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSServicePolicy"
}

resource "aws_iam_role" "eks_nodes" {
  name = "${local.name_prefix}-nodes"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_worker_node" {
  role       = aws_iam_role.eks_nodes.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "eks_cni_policy" {
  role       = aws_iam_role.eks_nodes.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

resource "aws_iam_role_policy_attachment" "ecr_read_only" {
  role       = aws_iam_role.eks_nodes.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_iam_role_policy" "eks_nodes_extra" {
  name = "${local.name_prefix}-nodes-extra"
  role = aws_iam_role.eks_nodes.id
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
          "s3:GetObject", "s3:PutObject", "s3:ListBucket"
        ]
        Resource = ["arn:aws:s3:::${local.name_prefix}*", "arn:aws:s3:::${local.name_prefix}*/*"]
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:SendMessage", "sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = [
          "dynamodb:*"
        ]
        Resource = ["*"]
      }
    ]
  })
}

# ════════════════════════════════════════════════
# EKS CLUSTER
# ════════════════════════════════════════════════

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "20.8.5"

  cluster_name    = local.name_prefix
  cluster_version = "1.30"

  cluster_endpoint_private_access = true
  cluster_endpoint_public_access  = false

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  enable_cluster_creator_admin_permissions = true

  cluster_addons = {
    coredns    = { most_recent = true }
    kube-proxy = { most_recent = true }
    vpc-cni    = { most_recent = true }
    aws-ebs-csi-driver = {
      most_recent = true
      service_account_role_arn = module.ebs_csi_driver_irsa.iam_role_arn
    }
  }

  eks_managed_node_groups = {
    general = {
      desired_size = 3
      min_size     = 3
      max_size     = 10

      instance_types = ["t3.large", "t3.xlarge"]
      capacity_type  = "ON_DEMAND"

      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size = 50
            volume_type = "gp3"
            encrypted   = true
          }
        }
      }

      labels = {
        nodegroup-type = "general"
      }

      tags = merge(local.tags, { "k8s.io/cluster-autoscaler/enabled" = "true" })
    }

    spot = {
      desired_size = 2
      min_size     = 2
      max_size     = 20

      instance_types = ["c5.large", "c5.xlarge", "c5.2xlarge"]
      capacity_type  = "SPOT"

      k8s_labels = {
        nodegroup-type = "spot"
        workload-type  = "batch"
      }

      taints = {
        spot = {
          key    = "spot"
          value  = "true"
          effect = "NO_SCHEDULE"
        }
      }

      tags = local.tags
    }
  }

  node_security_group_additional_rules = {
    ingress_self_all = {
      description = "Internal cluster communication"
      from_port   = 0
      to_port     = 65535
      protocol    = "-1"
      self        = true
    }
    egress_all = {
      description = "All outbound"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  tags = local.tags
}

# ════════════════════════════════════════════════
# IRSA - IAM Roles for Service Accounts
# ════════════════════════════════════════════════

module "ebs_csi_driver_irsa" {
  source = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "5.39.1"

  role_name = "${local.name_prefix}-ebs-csi"

  attach_ebs_csi_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:ebs-csi-controller-sa"]
    }
  }
}

resource "aws_iam_role" "worker_sa" {
  name = "${local.name_prefix}-worker-sa"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRoleWithWebIdentity"
      Effect = "Allow"
      Principal = {
        Federated = module.eks.oidc_provider_arn
      }
      Condition = {
        StringEquals = {
          "${replace(module.eks.cluster_oidc_issuer_url, "https://", "")}:sub" = "system:serviceaccount:default:worker-sa"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "worker_sa_policy" {
  name = "${local.name_prefix}-worker-sa-policy"
  role = aws_iam_role.worker_sa.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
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
          "sqs:SendMessage", "sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"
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
          "ssm:GetParameter*"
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
  value = "postgresql://appadmin:${var.db_password}@${module.rds.cluster_endpoint}/appdb"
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
    workers_count         = 10
    scraper_interval_min  = 15
    log_level             = "INFO"
    dd_trace_enabled      = true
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
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "random_id" "suffix" { byte_length = 4 }

# ════════════════════════════════════════════════
# RDS AURORA POSTGRESQL
# ════════════════════════════════════════════════

module "rds" {
  source = "terraform-aws-modules/rds-aurora/aws"
  version = "2.44.0"

  name              = "${local.name_prefix}-aurora"
  engine            = "aurora-postgresql"
  engine_version    = "16.3"
  master_username   = "appadmin"
  master_password   = var.db_password
  database_name     = "appdb"

  vpc_id                = module.vpc.vpc_id
  subnets               = module.vpc.private_subnets
  create_security_group = true
  allowed_cidr_blocks   = module.vpc.private_subnets_cidr_blocks

  instance_class = "db.r6g.large"
  instances = {
    writer = {}
    reader1 = { instance_class = "db.r6g.large" }
    reader2 = { instance_class = "db.r6g.large" }
  }

  storage_encrypted        = true
  backup_retention_period  = 35
  preferred_backup_window  = "03:00-04:00"
  preferred_maintenance_window = "Mon:04:00-Mon:05:00"

  enabled_cloudwatch_logs_exports = ["postgresql"]

  deletion_protection = true
  skip_final_snapshot = false

  tags = local.tags
}

# ════════════════════════════════════════════════
# SQS
# ════════════════════════════════════════════════

resource "aws_sqs_queue" "worker" {
  name                        = "${local.name_prefix}-worker"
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

resource "aws_sqs_queue" "scraper" {
  name = "${local.name_prefix}-scraper"
  tags = local.tags
}

# ════════════════════════════════════════════════
# DYNAMODB (Estado dos Workers)
# ════════════════════════════════════════════════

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
# KARPENTER - AUTO SCALING DE NODES
# ════════════════════════════════════════════════

module "karpenter" {
  source = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "20.8.5"

  cluster_name           = module.eks.cluster_name
  enable_v1beta1         = false
  enable_irsa            = true
  irsa_oidc_provider_arn = module.eks.oidc_provider_arn

  node_iam_role_additional_policies = {
    AmazonSSMManagedInstanceCore = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
    S3Access = aws_iam_policy.karpenter_s3.arn
    SQSAccess = aws_iam_policy.karpenter_sqs.arn
  }

  tags = local.tags
}

resource "aws_iam_policy" "karpenter_s3" {
  name = "${local.name_prefix}-karpenter-s3"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
      Resource = [
        aws_s3_bucket.data.arn,
        "${aws_s3_bucket.data.arn}/*",
        aws_s3_bucket.scraper.arn,
        "${aws_s3_bucket.scraper.arn}/*"
      ]
    }]
  })
}

resource "aws_iam_policy" "karpenter_sqs" {
  name = "${local.name_prefix}-karpenter-sqs"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
      Resource = [aws_sqs_queue.worker.arn, aws_sqs_queue.scraper.arn]
    }]
  })
}

resource "kubectl_manifest" "karpenter_provisioner" {
  depends_on = [module.karpenter]

  yaml_body = <<YAML
apiVersion: karpenter.sh/v1beta1
kind: NodePool
metadata:
  name: default
spec:
  template:
    spec:
      requirements:
        - key: "karpenter.sh/capacity-type"
          operator: In
          values: ["spot", "on-demand"]
        - key: "node.kubernetes.io/instance-type"
          operator: In
          values: ["c5.large", "c5.xlarge", "c5.2xlarge", "r5.large", "r5.xlarge"]
      nodeClassRef:
        name: default
  limits:
    cpu: 200
  disruption:
    consolidationPolicy: WhenEmpty
    consolidateAfter: 30s
---
apiVersion: karpenter.k8s.aws/v1beta1
kind: EC2NodeClass
metadata:
  name: default
spec:
  amiFamily: AL2
  role: ${module.karpenter.node_iam_role_name}
  subnetSelectorTerms:
    - tags:
        "kubernetes.io/cluster/${local.name_prefix}": owned
  securityGroupSelectorTerms:
    - tags:
        "kubernetes.io/cluster/${local.name_prefix}": owned
  blockDeviceMappings:
    - deviceName: /dev/xvda
      ebs:
        volumeSize: 100Gi
        volumeType: gp3
        encrypted: true
YAML
}

# ════════════════════════════════════════════════
# MANIFESTOS KUBERNETES (via kubectl provider)
# ════════════════════════════════════════════════

provider "kubectl" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
  token                  = data.aws_eks_cluster_auth.main.token
}

data "aws_eks_cluster_auth" "main" {
  name = module.eks.cluster_name
}

# Namespaces
resource "kubectl_namespace" "frontend" {
  metadata {
    name = "frontend"
  }
}

resource "kubectl_namespace" "workers" {
  metadata {
    name = "workers"
  }
}

resource "kubectl_namespace" "scrapers" {
  metadata {
    name = "scrapers"
  }
}

resource "kubectl_namespace" "observability" {
  metadata {
    name = "observability"
  }
}

# Deployments via Helm
resource "helm_release" "ingress_nginx" {
  name       = "ingress-nginx"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  namespace  = "ingress-nginx"
  create_namespace = true

  set {
    name  = "controller.service.type"
    value = "LoadBalancer"
  }
  set {
    name  = "controller.service.annotations.service\\.beta\\.kubernetes\\.io/aws-load-balancer-type"
    value = "external"
  }
  set {
    name  = "controller.service.annotations.service\\.beta\\.kubernetes\\.io/aws-load-balancer-scheme"
    value = "internet-facing"
  }
  set {
    name  = "controller.service.annotations.service\\.beta\\.kubernetes\\.io/aws-load-balancer-ssl-cert"
    value = var.certificate_arn
  }
}

# Datadog Agent via Helm
resource "helm_release" "datadog" {
  count = var.datadog_api_key != "" ? 1 : 0

  name       = "datadog"
  repository = "https://helm.datadoghq.com"
  chart      = "datadog"
  namespace  = "observability"

  set {
    name  = "datadog.apiKey"
    value = var.datadog_api_key
  }
  set {
    name  = "datadog.site"
    value = var.datadog_site
  }
  set {
    name  = "datadog.logs.enabled"
    value = "true"
  }
  set {
    name  = "datadog.apm.enabled"
    value = "true"
  }
  set {
    name  = "clusterAgent.rbac.create"
    value = "true"
  }
  set {
    name  = "agents.containers.logLevel"
    value = "INFO"
  }
}

# Grafana via Helm (com Prometheus)
resource "helm_release" "grafana" {
  name       = "grafana"
  repository = "https://grafana.github.io/helm-charts"
  chart      = "grafana"
  namespace  = "observability"

  set {
    name  = "adminPassword"
    value = var.grafana_admin_password
  }
  set {
    name  = "service.type"
    value = "ClusterIP"
  }
  set {
    name  = "persistence.enabled"
    value = "true"
  }
  set {
    name  = "persistence.size"
    value = "10Gi"
  }
  set {
    name  = "datasources.datasources\\.yaml.apiVersion"
    value = "1"
  }
  set {
    name  = "datasources.datasources\\.yaml.datasources[0].name"
    value = "Prometheus"
  }
  set {
    name  = "datasources.datasources\\.yaml.datasources[0].type"
    value = "prometheus"
  }
  set {
    name  = "datasources.datasources\\.yaml.datasources[0].url"
    value = "http://kube-prometheus-stack-prometheus.observability:9090"
  }
}

# Prometheus Stack
resource "helm_release" "kube_prometheus_stack" {
  name       = "kube-prometheus-stack"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  namespace  = "observability"

  set {
    name  = "grafana.enabled"
    value = "false"
  }
  set {
    name  = "alertmanager.enabled"
    value = "true"
  }
  set {
    name  = "prometheus.prometheusSpec.scrapeInterval"
    value = "30s"
  }
  set {
    name  = "prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.accessModes[0]"
    value = "ReadWriteOnce"
  }
  set {
    name  = "prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage"
    value = "50Gi"
  }
}

# ════════════════════════════════════════════════
# CLOUDWATCH (MONITORAMENTO COMPLEMENTAR)
# ════════════════════════════════════════════════

resource "aws_cloudwatch_metric_alarm" "rds_connections" {
  alarm_name          = "${local.name_prefix}-rds-connections"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 100
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    DBClusterIdentifier = module.rds.cluster_id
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

# ════════════════════════════════════════════════
# OUTPUTS
# ════════════════════════════════════════════════

output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "rds_endpoint" {
  value = module.rds.cluster_endpoint
}

output "rds_reader_endpoint" {
  value = module.rds.cluster_reader_endpoint
}

output "worker_queue_url" {
  value = aws_sqs_queue.worker.id
}

output "ssm_prefix" {
  value = "/${local.name_prefix}/"
}

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --region us-east-1 --name ${module.eks.cluster_name}"
}
