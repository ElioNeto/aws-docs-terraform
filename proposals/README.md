# 5 Propostas de Arquitetura AWS para Plataforma de Dados

---

## Sumário

1. [Visão Geral](#1-visão-geral)
2. [Tabela Comparativa](#2-tabela-comparativa)
3. [Proposta 1: ECS Fargate](#3-proposta-1-ecs-fargate-serverless-containers)
4. [Proposta 2: EKS Kubernetes](#4-proposta-2-eks-kubernetes)
5. [Proposta 3: Serverless Lambda + API Gateway](#5-proposta-3-serverless-lambda--api-gateway)
6. [Proposta 4: EC2 + ASG Tradicional](#6-proposta-4-ec2--asg-tradicional)
7. [Proposta 5: Híbrido ECS + Lambda + Batch](#7-proposta-5-híbrido-ecs--lambda--batch)
8. [Recomendações](#8-recomendações)

---

## 1. Visão Geral

### Requisitos da Arquitetura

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

### Premissas Comuns

- Região: `us-east-1`
- Alta disponibilidade (Multi-AZ)
- Criptografia em repouso e trânsito
- CI/CD via CodePipeline
- Monitoramento 24/7

---

## 2. Tabela Comparativa

| Aspecto | **1. Fargate** | **2. EKS** | **3. Serverless** | **4. EC2+ASG** | **5. Híbrido** |
|---|---|---|---|---|---|
| **Gerenciamento** | Nível contêiner | Nível cluster | Zero | Completo (SO) | Misto |
| **Custo estimado/mês** | $$$ | $$$$ | $$ | $$$ | $$$ |
| **Tempo de setup** | Médio (dias) | Alto (semanas) | Baixo (horas) | Médio (dias) | Médio (dias) |
| **Elasticidade** | Automática (rápida) | Karpenter (rápida) | Imediata | Auto Scaling (lenta) | Automática |
| **Workers 10x** | 10 tasks Fargate | 10 pods | 50 concur. Lambda | 5 ASG com c5.2x | Lambda + Batch |
| **Frontends React** | ECS + ALB | K8s + Ingress | S3 + CloudFront | EC2 + ALB | ECS + ALB |
| **Scrapers** | ECS Fargate | K8s CronJob | EventBridge + Lambda | EC2 + ASG | AWS Batch |
| **PostgreSQL** | RDS Multi-AZ | Aurora | Aurora Serverless v2 | RDS Multi-AZ | Aurora Serverless v2 |
| **Grafana** | ECS sidecar | Helm chart | Grafana Cloud | EC2 dedicada | Grafana Cloud |
| **Datadog** | Sidecar container | DaemonSet | Forwarder Lambda | Agent EC2 | Misto |
| **SSM/IAM** | Completo | IRSA | Lambda env | Instance Profile | Misto |
| **Complexidade** | Média | Alta | Baixa | Média | Média-Alta |
| **Portabilidade** | Média | Alta | Baixa | Média | Média |

---

## 3. Proposta 1: ECS Fargate (Serverless Containers)

### Diretório: `proposals/1-fargate/`

### Arquitetura
```
                    ┌─────────────┐
                    │  Route 53   │
                    └──────┬──────┘
                           │
                    ┌──────▼──────┐
                    │  ALB (HTTPS) │
                    └──┬───────┬──┘
                       │       │
              ┌────────▼──┐ ┌──▼────────┐
              │ Admin     │ │ Public    │
              │ Frontend  │ │ Frontend  │
              │ (ECS x2)  │ │ (ECS x3)  │
              └────────────┘ └───────────┘
                       │
              ┌────────▼─────────────┐
              │  Service Connect     │
              │  (namespace interno) │
              └────────┬─────────────┘
                       │
         ┌─────────────┼──────────────┐
         │             │              │
   ┌─────▼────┐  ┌─────▼────┐  ┌─────▼────┐
   │ Workers  │  │ Scrapers │  │ API      │
   │ Python   │  │ Python   │  │ (ECS)    │
   │ (10x)    │  │ (3x)     │  │          │
   └─────┬────┘  └─────┬────┘  └──────────┘
         │             │
   ┌─────▼────┐  ┌─────▼────┐
   │ SQS      │  │ SQS      │
   │ Worker   │  │ Scraper  │
   └──────────┘  └──────────┘
```

### Pontos Fortes
- Fargate elimina gerenciamento de servidores
- Service Connect para comunicação entre serviços
- Auto Scaling por CPU/Memória
- Integração nativa com ALB, CloudWatch, ECR

### Pontos Fracos
- Cold start em Fargate (segundos)
- Custo por vCPU/hora (premium sobre EC2)
- Debugging limitado comparado a EC2

### Quando Usar
- Equipes familiarizadas com Docker
- Aplicações 12-factor app
- Tráfego previsível com picos moderados

### Terraform
```bash
cd proposals/1-fargate
terraform init
terraform plan
terraform apply
```

---

## 4. Proposta 2: EKS Kubernetes

### Diretório: `proposals/2-eks/`

### Arquitetura
```
                    ┌─────────────┐
                    │  Route 53   │
                    └──────┬──────┘
                           │
                    ┌──────▼──────┐
                    │  NGINX      │
                    │  Ingress    │
                    └──┬───────┬──┘
                       │       │
              ┌────────▼──┐ ┌──▼────────┐
              │ Admin     │ │ Public    │
              │ (Deploy)  │ │ (Deploy)  │
              │ namespace │ │ namespace │
              └────────────┘ └───────────┘

┌──────────────────── EKS Cluster ──────────────────┐
│  ┌─────────┐  ┌─────────┐  ┌──────────────────┐  │
│  │ General │  │  Spot   │  │ Karpenter        │  │
│  │ Nodes   │  │  Nodes  │  │ (auto-provision) │  │
│  │ t3.lrg  │  │  c5.lrg │  │                  │  │
│  │ 3-10    │  │  2-20   │  │                  │  │
│  └─────────┘  └─────────┘  └──────────────────┘  │
│                                                   │
│  Namespaces: frontend, workers, scrapers, obs     │
│                                                   │
│  Add-ons: Datadog (DaemonSet), Prometheus +       │
│           Grafana, Fluent Bit (logs)              │
└───────────────────────────────────────────────────┘
```

### Pontos Fortes
- Portabilidade (mesmo código roda em qualquer K8s)
- Ecossistema maduro (Helm, Operators, CRDs)
- Karpenter para escalabilidade instantânea
- Isolamento por namespaces
- Ideal para GitOps (ArgoCD, Flux)

### Pontos Fracos
- Maior complexidade operacional
- Curva de aprendizado alta
- Custo do plano de controle EKS
- Manutenção de add-ons e upgrades

### Quando Usar
- Equipes com expertise Kubernetes
- Migração multi-cloud
- Projetos que usam operadores K8s
- Organizações que padronizaram em K8s

### Terraform
```bash
cd proposals/2-eks
terraform init
terraform plan
terraform apply
aws eks update-kubeconfig --region us-east-1 --name eks-stack
```

---

## 5. Proposta 3: Serverless Lambda + API Gateway

### Diretório: `proposals/3-serverless/`

### Arquitetura
```
                    ┌─────────────┐
                    │  Route 53   │
                    └──────┬──────┘
                           │
              ┌────────────▼────────────┐
              │    CloudFront CDN       │
              │  admin.* + app.*        │
              └──┬───────────────┬──────┘
                 │               │
           ┌─────▼────┐   ┌─────▼────┐
           │ S3 Admin │   │ S3 Public│
           │ (React)  │   │ (React)  │
           └──────────┘   └──────────┘

                    ┌─────────────────┐
                    │ API Gateway HTTP │
                    └────────┬─────────┘
                             │
                    ┌────────▼─────────┐
                    │ Lambda API       │
                    │ (handler)        │
                    └────────┬─────────┘
                             │
         ┌───────────────────┼────────────────┐
         │                   │                 │
   ┌─────▼────┐       ┌─────▼────┐     ┌──────▼─────┐
   │ Lambda   │       │ Lambda   │     │ EventBridge│
   │ Workers  │       │ Scrapers │     │ Scheduler  │
   │ (50 conc)│       │(20 conc) │     │            │
   └─────┬────┘       └─────┬────┘     └──────┬─────┘
         │                  │                  │
   ┌─────▼────┐       ┌─────▼────┐            │
   │ SQS      │       │ SQS      │            │
   │ Worker   │       │ Scraper  │            │
   └──────────┘       └──────────┘            │
                                              │
         Aurora Serverless v2 (PostgreSQL) ◄──┘
```

### Pontos Fortes
- **Zero gerenciamento** de servidores
- Pagamento por execução (custo sob demanda)
- Escala instantânea (milhares de execuções)
- Ideal para cargas com picos variáveis
- Menor TCO para tráfego baixo/médio

### Pontos Fracos
- Timeout de 15 minutos (Lambda)
- Cold start (especialmente em VPC)
- Limite de 10GB de memória
- Debugging mais complexo

### Quando Usar
- Aplicações event-driven
- Picos de tráfego imprevisíveis
- Orçamento limitado (startups)
- Equipes com foco em produtividade

### Terraform
```bash
cd proposals/3-serverless
terraform init
terraform plan
terraform apply
```

---

## 6. Proposta 4: EC2 + ASG (Tradicional)

### Diretório: `proposals/4-ec2/`

### Arquitetura
```
                    ┌─────────────┐
                    │  Route 53   │
                    └──────┬──────┘
                           │
                    ┌──────▼──────┐
                    │  ALB (HTTPS) │
                    └──┬───────┬──┘
                       │       │
              ┌────────▼──┐ ┌──▼────────┐
              │ ASG Admin │ │ ASG Public│
              │ t3.large  │ │ t3.large  │
              │ min:2     │ │ min:3     │
              │ max:6     │ │ max:10    │
              └────────────┘ └───────────┘

                    ┌──────────────┐
                    │ ASG Workers  │
                    │ c5.2xlarge   │
                    │ min:5 max:20 │
                    │ 10 workers   │
                    │ por instância│
                    └──────┬───────┘
                           │
              ┌────────────▼──────────┐
              │ AWS Batch (Scrapers)  │
              │ Compute Environment   │
              │ c5.xlarge SPOT        │
              └───────────────────────┘

                    ┌──────────────┐
                    │ RDS Multi-AZ │
                    │ r6g.2xlarge  │
                    │ 500GB gp3    │
                    └──────────────┘

                    ┌──────────────┐
                    │ EC2 Grafana  │
                    │ t3.large     │
                    └──────────────┘
```

### Pontos Fortes
- **Máximo controle** sobre o sistema operacional
- Performance previsível e consistente
- Custos fixos (Reserved Instances = 40% desconto)
- Compatível com qualquer aplicação
- Debugging completo (SSH Session Manager)

### Pontos Fracos
- Alta sobrecarga operacional
- Patches de segurança manuais
- Elasticidade lenta (minutos para escalar)
- Maior custo de engenharia (manutenção)

### Quando Usar
- Migrações lift-and-shift
- Requisitos de compliance específicos de SO
- Aplicações legadas que exigem kernel tuning
- Equipes com sysadmins experientes

### Terraform
```bash
cd proposals/4-ec2
terraform init
terraform plan
terraform apply
```

---

## 7. Proposta 5: Híbrido (ECS + Lambda + Batch)

### Diretório: `proposals/5-hybrid/`

### Arquitetura
```
                    ┌─────────────┐
                    │  Route 53   │
                    └──────┬──────┘
                           │
                    ┌──────▼──────┐
                    │  ALB (HTTPS) │
                    └──┬───────┬──┘
                       │       │
              ┌────────▼──┐ ┌──▼────────┐
              │ ECS Admin  │ │ ECS Public│
              │ (Fargate)  │ │ (Fargate) │
              │ 2 tasks    │ │ 3 tasks   │
              └────────────┘ └───────────┘

                    ┌─────────────────┐
                    │ API Gateway     │
                    │ (HTTP API)      │
                    └────────┬────────┘
                             │
                    ┌────────▼────────┐
                    │ Lambda API      │
                    └────────┬────────┘
                             │

┌─────────── Lambda ───────────┐  ┌────── AWS Batch ──────┐
│  ┌──────────────────────┐    │  │  ┌─────────────────┐  │
│  │ Workers (Python)     │    │  │  │ Compute Env     │  │
│  │ 30 concurrent        │    │  │  │ SPOT c5/r5      │  │
│  │ SQS trigger          │    │  │  │ 0-256 vCPUs     │  │
│  └──────────────────────┘    │  │  └─────────────────┘  │
│                              │  │  ┌─────────────────┐  │
│  ┌──────────────────────┐    │  │  │ Scrapers (Batch)│  │
│  │ Orchestrator         │────┼──┼─►│ Heavy Workers   │  │
│  │ (EventBridge)        │    │  │  │ 4vCPU/8GB       │  │
│  └──────────────────────┘    │  │  └─────────────────┘  │
└──────────────────────────────┘  └───────────────────────┘

                    ┌─────────────────┐
                    │ Aurora Serverless│
                    │ 0.5 - 32 ACUs   │
                    └─────────────────┘
```

### Pontos Fortes
- **Melhor de cada mundo**: cada serviço no ambiente ideal
- Frontends em Fargate (contêineres leves)
- Workers leves em Lambda (escala instantânea)
- Scrapers pesados em Batch (SPOT = 70% economia)
- Aurora Serverless v2 escala sob demanda

### Pontos Fracos
- Complexidade de integração entre serviços
- Múltiplos paradigmas (contêiner, serverless, batch)
- Monitoramento distribuído mais complexo
- Times precisam de conhecimento multidisciplinar

### Quando Usar
- Cargas de trabalho heterogêneas
- Mistura de workloads leves e pesadas
- Equipes maduras com diversidade técnica
- Otimização de custos por workload

### Terraform
```bash
cd proposals/5-hybrid
terraform init
terraform plan
terraform apply
```

---

## 8. Recomendações

### Se você quer priorizar...

#### Simplicidade operacional
```
1. Proposta 3 (Serverless Lambda)
2. Proposta 1 (ECS Fargate)
3. Proposta 5 (Híbrido)
```

#### Menor custo mensal
```
1. Proposta 3 (Serverless - paga por uso)
2. Proposta 5 (Híbrido - Batch SPOT)
3. Proposta 1 (Fargate)
```

#### Máximo desempenho
```
1. Proposta 4 (EC2 - bare metal possible)
2. Proposta 2 (EKS - Karpenter)
3. Proposta 5 (Híbrido - Batch)
```

#### Portabilidade / Multi-cloud
```
1. Proposta 2 (EKS - padrão K8s)
2. Proposta 4 (EC2 - portable)
```

### Recomendação do Arquiteto

| Perfil da Equipe | Proposta |
|---|---|
| **Startup/Produto novo** (time enxuto, quer velocity) | **3. Serverless** |
| **Empresa estabelecida** (time DevOps experiente) | **1. Fargate** |
| **Organização K8s-first** (GitOps, multiplataforma) | **2. EKS** |
| **Migração de Datacenter** (lift-and-shift, legado) | **4. EC2** |
| **Equipe madura** (diversidade técnica, otimização) | **5. Híbrido** |

### Checklist para Decisão Final

- [ ] Qual o tamanho e senioridade do time?
- [ ] Qual o orçamento mensal projetado?
- [ ] Existem restrições de compliance/regulatórias?
- [ ] Qual a tolerância a downtime?
- [ ] A aplicação precisa ser multi-cloud?
- [ ] Qual o volume de dados e throughput esperado?
- [ ] Existem picos de tráfego previsíveis?
- [ ] Precisa de suporte a GPUs (ML)?

---

> **Próximo passo:** Escolha a proposta que melhor se adequa ao seu cenário e execute `terraform apply` no diretório correspondente. Para Grafana Cloud ou Datadog, configure as chaves de API nos parâmetros SSM correspondentes.
