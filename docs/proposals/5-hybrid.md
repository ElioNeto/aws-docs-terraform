# Proposta 5: Híbrido (ECS + Lambda + Batch)

**Diretório Terraform:** `proposals/5-hybrid/`

## Arquitetura

<div class="diagram-container">

![Diagrama de Arquitetura - Híbrido](../assets/diagrams/5-hybrid.svg)

</div>
```mermaid
graph TB
    subgraph "DNS & CDN"
        R53["Route 53"]
    end

    subgraph "Load Balancer"
        ALB["ALB HTTPS"]
    end

    subgraph "ECS Fargate - Frontends"
        ADMIN["Frontend Admin<br/>React<br/>2 tasks"]
        PUBLIC["Frontend Public<br/>React<br/>3 tasks"]
    end

    subgraph "API Gateway HTTP"
        GW["API Gateway"]
        API_LAMBDA["Lambda API Handler<br/>Python 3.12"]
    end

    subgraph "Lambda - Workers Leves"
        LAMBDA_W["Python Workers<br/>30 concorrências<br/>1024MB / 300s"]
        ORCH["Orquestrador<br/>EventBridge trigger<br/>a cada 1 hora"]
    end

    subgraph "AWS Batch - Scrapers Pesados"
        BATCH_ENV["Compute Environment<br/>SPOT instances<br/>c5.xlarge / r5.xlarge"]
        BATCH_QUEUE["Job Queue<br/>Prioridade 10"]
        BATCH_JOB["Scrapers<br/>2vCPU / 4GB<br/>Batch Job Definition"]
        BATCH_HEAVY["Heavy Workers<br/>4vCPU / 8GB<br/>Batch Job Definition"]
    end

    subgraph "Database"
        AURORA["Aurora Serverless v2<br/>PostgreSQL<br/>0.5 - 32 ACUs"]
    end

    subgraph "Storage"
        S3_DATA["S3 Data Lake"]
        S3_BATCH_IN["S3 Batch Input"]
        S3_BATCH_OUT["S3 Batch Output"]
        S3_LOGS["S3 Logs"]
    end

    subgraph "Filas & Estado"
        SQS_W["SQS Worker Queue"]
        SQS_BATCH["SQS Batch Jobs"]
        DLQ["SQS DLQ"]
        DDB["DynamoDB State"]
    end

    subgraph "Observabilidade"
        CW["CloudWatch Dashboard<br/>Cross-service"]
        SNS["SNS Alerts"]
    end

    subgraph "Gerenciamento"
        SSM["SSM Parameter Store<br/>/hybrid-stack/*"]
        IAM["IAM Roles<br/>ECS + Lambda + Batch"]
    end

    R53 --> ALB
    ALB --> ADMIN
    ALB --> PUBLIC
    ADMIN --> GW
    PUBLIC --> GW
    GW --> API_LAMBDA
    API_LAMBDA --> AURORA
    API_LAMBDA --> DDB
    ORCH --> SQS_W
    ORCH --> BATCH_QUEUE
    SQS_W --> LAMBDA_W
    LAMBDA_W --> AURORA
    LAMBDA_W --> S3_DATA
    LAMBDA_W --> DDB
    BATCH_QUEUE --> BATCH_JOB
    BATCH_QUEUE --> BATCH_HEAVY
    BATCH_JOB --> S3_BATCH_IN
    BATCH_JOB --> S3_BATCH_OUT
    BATCH_HEAVY --> S3_DATA
    BATCH_HEAVY --> AURORA
    ALL --> CW
    ALL --> SSM
    ALL --> IAM
    LAMBDA_W --> DLQ

    subgraph ALL [All Services]
        ADMIN
        PUBLIC
        LAMBDA_W
        ORCH
        BATCH_JOB
        BATCH_HEAVY
    end
```

## Matriz de Decisão por Workload

| Workload | Serviço | Motivo |
|---|---|---|
| **Frontend Admin** | ECS Fargate | Contêiner leve, escala rápida |
| **Frontend Public** | ECS Fargate | Contêiner leve, ALB integration |
| **Workers (leves)** | Lambda | Serverless, escala instantânea |
| **Scrapers (pesados)** | AWS Batch | SPOT instances, até 256 vCPUs |
| **API** | Lambda + API Gateway | Serverless, auto-escala |
| **Orquestração** | EventBridge + Lambda | Cron jobs serverless |
| **Banco** | Aurora Serverless v2 | Escala automática 0.5-32 ACUs |

## Componentes

### ECS Fargate (Frontends)
- Admin: 2 tasks, 512 CPU / 1024 RAM
- Public: 3 tasks, 512 CPU / 1024 RAM
- Auto Scaling por CPU (target 70%)

### Lambda (Workers Leves + Orquestração)
- Workers: 30 concorrências, SQS trigger, 1024MB / 300s
- Orquestrador: EventBridge a cada 1h, dispara Batch jobs
- API Handler: 512MB / 30s, atrás do API Gateway

### AWS Batch (Scrapers Pesados)
- Compute Environment: SPOT (até 70% desconto)
- vCPUs máximos: 256
- Job Definitions:
  - Scrapers: 2vCPU / 4GB
  - Heavy Workers: 4vCPU / 8GB

### Aurora Serverless v2
- 0.5 a 32 ACUs (escala automática)
- Ideal para cargas com picos
- 1 writer + 1 reader

## Prós e Contras

**Prós**
- Cada workload no serviço ideal
- Frontends leves em Fargate
- Workers escalam instantaneamente em Lambda
- Scrapers pesados em Batch SPOT (70% economia)
- Aurora Serverless escala sob demanda

**Contras**
- Complexidade de integração entre serviços
- Múltiplos paradigmas (contêiner, serverless, batch)
- Monitoramento distribuído mais complexo
- Time multidisciplinar necessário

## Mitigação de Vendor Lock-in

| Serviço AWS | Risco | Alternativa | Esforço |
|---|---|---|---|
| **ECS Fargate** | Alto | EKS + Fargate (K8s padrão) | Médio |
| **Lambda** | Muito alto | Knative, OpenFaaS, Cloud Run | Alto |
| **AWS Batch** | Alto | Nomad batch, Kubernetes Jobs + Kueue | Alto |
| **API Gateway** | Alto | Kong, APISIX, Envoy | Médio |
| **Aurora** | Baixo | PostgreSQL padrão com operadores K8s | Baixo |
| **SQS** | Alto | Kafka, RabbitMQ, Redis Streams | Alto |

### Abordagem Híbrida também para Multi-Cloud

A complexidade do híbrido permite substituir componentes individualmente:

1. **ECS → EKS**: Contêineres em K8s padrão sem mudar aplicação
2. **Lambda → Knative**: Serverless em K8s (portável)
3. **Batch → Kubernetes Jobs**: Kueue + Karpenter para batch
4. **Rota de migração gradual**: Substitua um componente por vez

### Estratégia de Saída

| Passo | Ação | Impacto |
|---|---|---|
| 1 | Extrair workers Lambda para contêineres | Código portável |
| 2 | Mover frontends ECS para EKS | K8s padrão |
| 3 | Substituir Batch por K8s Jobs + Volcano | Batch em K8s |
| 4 | API Gateway → Envoy + Knative | Serverless em K8s |
| 5 | Resultado: Cluster K8s único multi-cloud | Portabilidade total |

## Como Executar

```bash
cd proposals/5-hybrid
terraform init
terraform plan
terraform apply
```
