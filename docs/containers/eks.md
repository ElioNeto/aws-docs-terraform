# Amazon EKS (Elastic Kubernetes Service)

## O que é?
Serviço gerenciado de **Kubernetes** compatível com upstream Kubernetes.

## Características
- **Control plane gerenciado:** Master nodes gerenciados pela AWS
- **Node groups:** Managed node groups (EC2) ou Fargate
- **Integration:** IAM, VPC, ALB, ECR, CloudWatch
- **Cluster Auto Scaling:** Escala automática de nodes
- **IRSA:** IAM Roles for Service Accounts
- **EKS Anywhere:** Kubernetes gerenciado on-premises

## Casos de Uso
- Orquestração de contêineres em escala empresarial
- Aplicações que precisam de portabilidade (multi-cloud)
- Projetos que usam ecossistema Kubernetes
- ML workloads com GPUs (Kubeflow, Ray)

## Exemplo Terraform

```hcl
resource "aws_eks_cluster" "main" {
  name     = "cluster-k8s-prod"
  role_arn = aws_iam_role.eks_cluster.arn
  version  = "1.27"

  vpc_config {
    subnet_ids              = var.private_subnet_ids
    endpoint_private_access = true
    endpoint_public_access  = false
  }

  enabled_cluster_log_types = ["api", "audit", "authenticator"]

  tags = {
    Name = "EKS-Cluster-Prod"
  }
}

resource "aws_eks_node_group" "workers" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "workers-standard"
  node_role_arn   = aws_iam_role.eks_nodes.arn
  subnet_ids      = var.private_subnet_ids

  scaling_config {
    desired_size = 3
    max_size     = 10
    min_size     = 2
  }

  instance_types = ["t3.large"]

  ami_type = "AL2_x86_64"
  capacity_type = "ON_DEMAND"

  update_config {
    max_unavailable = 1
  }

  tags = {
    Name = "EKS-Workers"
  }
}

resource "aws_eks_addon" "vpc_cni" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "vpc-cni"
  addon_version = "v1.15.0-eksbuild.1"
}

resource "aws_eks_addon" "coredns" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "coredns"
}

resource "aws_eks_addon" "kube_proxy" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "kube-proxy"
}
```
