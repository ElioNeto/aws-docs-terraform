# 5 Propostas de Arquitetura AWS para Plataforma de Dados

## Requisitos da Arquitetura

| Componente | Descrição |
|---|---|
| **Workers Python** | 10 workers concorrentes processando filas |
| **Frontends React** | Admin interno + Portal público |
| **Scrapers** | Coleta de dados de fontes externas | 
| **Banco de Dados** | PostgreSQL relacional |
| **Buckets S3** | Armazenamento de dados, logs, assets |
| **Observabilidade** | CloudWatch + Grafana + Datadog |
| **Gerenciamento** | SSM Parameter Store, Secrets Manager |
| **Segurança** | IAM, KMS, WAF, Shield |

## Tabela Comparativa

| Aspecto | **1. Fargate** | **2. EKS** | **3. Serverless** | **4. EC2+ASG** | **5. Híbrido** |
|---|---|---|---|---|---|
| **Gerenciamento** | Nível contêiner | Nível cluster | Zero | Completo (SO) | Misto |
| **Custo estimado/mês** | $$$ | $$$$ | $$ | $$$ | $$$ |
| **Elasticidade** | Automática | Karpenter | Imediata | Auto Scaling | Mista |
| **Workers 10x** | 10 tasks | 10 pods | 50 conc. Lambda | 5 ASG c5.2x | Lambda + Batch |
| **Frontends React** | ECS + ALB | K8s + Ingress | S3 + CloudFront | EC2 + ALB | ECS + ALB |
| **Scrapers** | ECS Fargate | K8s CronJob | EventBridge + Lambda | EC2 + ASG | AWS Batch |
| **PostgreSQL** | RDS Multi-AZ | Aurora | Aurora Serverless v2 | RDS Multi-AZ | Aurora Serverless v2 |
| **Complexidade** | Média | Alta | Baixa | Média | Média-Alta |
| **Portabilidade** | Média | Alta | Baixa | Média | Média |
| **Risco de Lock-in** | Médio | Baixo | Muito Alto | Baixo | Alto |

## Propostas

- [Proposta 1: ECS Fargate](1-fargate.md) — Serverless Containers
- [Proposta 2: EKS Kubernetes](2-eks.md) — Container Orchestration at Scale
- [Proposta 3: Serverless Lambda + API Gateway](3-serverless.md) — Zero Server Management
- [Proposta 4: EC2 + ASG Tradicional](4-ec2.md) — Traditional Infrastructure 
- [Proposta 5: Híbrido](5-hybrid.md) — Best of All Worlds

## Recomendações

| Perfil da Equipe | Proposta |
|---|---|
| **Startup/Produto novo** (time enxuto, quer velocity) | **3. Serverless** |
| **Empresa estabelecida** (time DevOps experiente) | **1. Fargate** |
| **Organização K8s-first** (GitOps, multiplataforma) | **2. EKS** |
| **Migração de Datacenter** (lift-and-shift, legado) | **4. EC2** |
| **Equipe madura** (diversidade técnica, otimização) | **5. Híbrido** |

## Vendor Lock-in: Resumo por Proposta

| Proposta | Nível | Principal Risco | Mitigação Chave |
|---|---|---|---|
| 1. Fargate | Médio | ECS + SQS | Docker images → portáveis para K8s |
| 2. EKS | **Baixo** | SQS | K8s padrão → roda em qualquer nuvem |
| 3. Serverless | **Muito Alto** | Lambda + API Gateway + SQS | Frameworks Serverless + container images |
| 4. EC2 | **Baixo** | S3 | SO + Docker + PostgreSQL → máxima portabilidade |
| 5. Híbrido | Alto | Lambda + ECS + Batch | Substituição gradual componente a componente |

Cada proposta inclui uma seção detalhada de mitigação de vendor lock-in com tabela de riscos e estratégia de saída.
