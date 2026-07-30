# Estimativa de Custos das Propostas

Tabelas comparativas de custo mensal estimado para cada proposta.

## Premissas

- Região: `us-east-1`
- Câmbio: US$ 1 = R$ 5,50
- Todos os valores são estimados (preço público sob demanda)
- Reserved Instances / Savings Plans podem reduzir em até 40%
- Transferência de dados não inclusa (pode variar muito)

---

## Proposta 1: ECS Fargate

| Serviço | Configuração | Qtd | Custo/mês (USD) |
|---|---|---|---|
| ECS Fargate (Admin) | 512 CPU / 1024 MB | 2 tasks | ~$62 |
| ECS Fargate (Public) | 512 CPU / 1024 MB | 3 tasks | ~$93 |
| ECS Fargate (Workers) | 1024 CPU / 2048 MB | 10 tasks | ~$520 |
| ECS Fargate (Scrapers) | 1024 CPU / 2048 MB | 3 tasks | ~$156 |
| ALB | 1 ALB + 2 TGs | 1 | ~$25 |
| RDS PostgreSQL | db.r6g.large, Multi-AZ, 200GB | 1 | ~$280 |
| NAT Gateway | 1 NAT GW | 1 | ~$35 |
| S3 | 500GB + PUT/GET | - | ~$15 |
| SQS + DynamoDB | PAY_PER_REQUEST | - | ~$20 |
| CloudWatch + Logs | 30GB logs/mês | - | ~$30 |
| **Total estimado** | | | **~$1.236/mês** |

---

## Proposta 2: EKS Kubernetes

| Serviço | Configuração | Qtd | Custo/mês (USD) |
|---|---|---|---|
| EKS Cluster | Plano de controle | 1 | ~$73 |
| Node Group (General) | t3.large on-demand | 3-10 | ~$450-$1.500 |
| Node Group (Spot) | c5.large SPOT | 2-20 | ~$100-$800 |
| ALB (Ingress Nginx) | NLB + Ingress | 1 | ~$25 |
| Aurora PostgreSQL | db.r6g.large, 1W + 2R, 100GB | 3 | ~$840 |
| NAT Gateway | 1 NAT GW | 1 | ~$35 |
| S3 | 500GB | - | ~$15 |
| EBS + Snapshots | 150GB gp3 | - | ~$20 |
| **Total estimado (médio)** | | | **~$1.558/mês** |

---

## Proposta 3: Serverless Lambda + API Gateway

| Serviço | Configuração | Qtd | Custo/mês (USD) |
|---|---|---|---|
| Lambda (Workers) | 1024MB, 50 conc., 5M exec/mês | - | ~$45 |
| Lambda (Scrapers) | 512MB, 20 conc., 1M exec/mês | - | ~$10 |
| Lambda (API) | 512MB, 500k exec/mês | - | ~$5 |
| API Gateway HTTP | 10M requests/mês | - | ~$42 |
| CloudFront | 100GB transferência | 2 distros | ~$15 |
| S3 (Frontends) | 5GB + 50k requests | 2 buckets | ~$1 |
| Aurora Serverless v2 | 0.5 - 64 ACUs, média 4 ACU | 1W + 1R | ~$350 |
| SQS + DynamoDB | PAY_PER_REQUEST | - | ~$20 |
| **Total estimado** | | | **~$488/mês** |

---

## Proposta 4: EC2 + ASG

| Serviço | Configuração | Qtd | Custo/mês (USD) |
|---|---|---|---|
| EC2 (Frontend Admin) | t3.large, 2-6 instâncias | 2 (médio) | ~$140 |
| EC2 (Frontend Public) | t3.large, 3-10 instâncias | 4 (médio) | ~$280 |
| EC2 (Workers) | c5.2xlarge, 5-20 instâncias | 8 (médio) | ~$1.120 |
| EC2 (Scrapers) | c5.xlarge, 2-6 instâncias | 3 (médio) | ~$210 |
| EC2 (Grafana) | t3.large | 1 | ~$70 |
| ALB | 1 ALB | 1 | ~$25 |
| RDS PostgreSQL | db.r6g.2xlarge, Multi-AZ, 500GB | 1 | ~$1.120 |
| NAT Gateway | 1 NAT GW | 1 | ~$35 |
| EBS | 250GB gp3 total | - | ~$30 |
| **Total estimado** | | | **~$3.030/mês** |

---

## Proposta 5: Híbrido (ECS + Lambda + Batch)

| Serviço | Configuração | Qtd | Custo/mês (USD) |
|---|---|---|---|
| ECS Fargate (Admin) | 512 CPU / 1024 MB | 2 tasks | ~$62 |
| ECS Fargate (Public) | 512 CPU / 1024 MB | 3 tasks | ~$93 |
| Lambda (Workers) | 1024MB, 30 conc., 3M exec/mês | - | ~$28 |
| Lambda (API + Orch.) | 512MB + 256MB | - | ~$8 |
| AWS Batch (SPOT) | c5/r5, 256 max vCPU, 100h/mês | - | ~$120 |
| API Gateway HTTP | 5M requests/mês | - | ~$21 |
| ALB | 1 ALB | 1 | ~$25 |
| Aurora Serverless v2 | 0.5 - 32 ACUs, média 3 ACU | 1W + 1R | ~$260 |
| S3 + Batch IO | 500GB + 10TB processado | - | ~$25 |
| NAT Gateway | 1 NAT GW | 1 | ~$35 |
| **Total estimado** | | | **~$677/mês** |

---

## Comparativo Final

| Proposta | Custo/mês | Perfil |
|---|---|---|
| 1. Fargate | ~$1.236 | Balanceado |
| 2. EKS | ~$1.558 (+ variável) | Escalabilidade |
| 3. Serverless | **~$488** | Econômico / Baixo tráfego |
| 4. EC2+ASG | ~$3.030 | Performance máxima |
| 5. Híbrido | ~$677 | Eficiência mista |

> **Nota:** Com Reserved Instances (1 ano), os custos EC2/RDS reduzem ~30%. Com Savings Plans (3 anos), até ~50%.
