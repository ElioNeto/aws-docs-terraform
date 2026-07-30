# Proposta 1: ECS Fargate (Serverless Containers)

**Diretório Terraform:** `proposals/1-fargate/`

## Arquitetura

<div class="diagram-container">

![Diagrama de Arquitetura - ECS Fargate](../assets/diagrams/1-fargate.svg)

</div>
```mermaid
graph TB
    subgraph "DNS & CDN"
        R53["Route 53"]
    end

    subgraph "Load Balancer"
        ALB["ALB HTTPS"]
    end

    subgraph "ECS Fargate Cluster"
        ADMIN["Frontend Admin<br/>React + Nginx<br/>2 tasks"]
        PUBLIC["Frontend Public<br/>React + Nginx<br/>3 tasks"]
        SC["Service Connect<br/>Namespace interno"]
        WORKERS["Python Workers<br/>10 tasks<br/>1024 CPU / 2GB RAM"]
        SCRAPERS["Python Scrapers<br/>3 tasks"]
    end

    subgraph "Filas & Estado"
        SQS_W["SQS Worker Queue"]
        SQS_S["SQS Scraper Queue"]
        DLQ["SQS Dead Letter Queue"]
        DDB["DynamoDB<br/>Worker State"]
    end

    subgraph "Banco de Dados"
        RDS["RDS PostgreSQL<br/>db.r6g.large<br/>Multi-AZ<br/>200GB gp3"]
    end

    subgraph "Storage"
        S3_DATA["S3 Data Lake"]
        S3_SCRAPER["S3 Scraper Output"]
        S3_LOGS["S3 Logs"]
    end

    subgraph "Observabilidade"
        CW["CloudWatch<br/>Dashboards + Alarms"]
        SNS["SNS Alerts"]
        DD["Datadog Forwarder Lambda"]
    end

    subgraph "Gerenciamento"
        SSM["SSM Parameter Store<br/>/fargate-stack/*"]
        IAM["IAM Roles<br/>ECS Execution + Task"]
    end

    R53 --> ALB
    ALB --> ADMIN
    ALB --> PUBLIC
    ADMIN --> SC
    PUBLIC --> SC
    SC --> WORKERS
    SC --> SCRAPERS
    WORKERS --> SQS_W
    SCRAPERS --> SQS_S
    SQS_W --> DLQ
    WORKERS --> DDB
    WORKERS --> RDS
    WORKERS --> S3_DATA
    SCRAPERS --> S3_SCRAPER
    WORKERS --> CW
    SCRAPERS --> CW
    ALB --> CW
    CW --> SNS
    WORKERS --> DD
    WORKERS --> SSM
    WORKERS --> IAM
```

## Componentes

### Frontends
- **Admin:** React em ECS Fargate, 2 tasks, ALB roteando `admin.*`
- **Public:** React em ECS Fargate, 3 tasks, ALB roteando `app.*`
- Auto Scaling por CPU (target 70%)

### Workers Python (10 instâncias)
- 10 tasks Fargate concorrentes (1 worker por task)
- CPU: 1024, Memória: 2048
- Consomem da SQS Worker Queue
- Escrita no S3 Data Lake e DynamoDB

### Scrapers (3 instâncias)
- 3 tasks Fargate com schedule EventBridge
- Saída no S3 Scraper Output

### Banco de Dados
- RDS PostgreSQL Multi-AZ (failover automático)
- Performance Insights habilitado
- Backup 30 dias

### SSM Parameter Store
- `/fargate-stack/database/url` (SecureString)
- `/fargate-stack/database/password` (SecureString)
- `/fargate-stack/datadog/api-key` (SecureString)
- `/fargate-stack/app/config` (String - JSON)
- `/fargate-stack/scraper/targets` (StringList)

## Prós e Contras

**Prós**
- Sem gerenciamento de servidores
- Escala automática por CPU/memória
- Integração nativa ALB + CloudWatch
- Service Connect para comunicação interna

**Contras**
- Cold start (segundos) em Fargate
- Custo premium sobre EC2
- Debugging limitado

## Mitigação de Vendor Lock-in

| Serviço AWS | Risco | Alternativa | Esforço |
|---|---|---|---|
| **ECS Fargate** | Alto (orquestrador proprietário) | Migrar para EKS (K8s padrão) ou nomad | Médio |
| **ALB** | Médio | NGINX Ingress + serviço de LB multi-cloud | Baixo |
| **RDS** | Baixo | PostgreSQL é padrão. Basta dump/restore em qualquer nuvem | Baixo |
| **S3** | Médio | S3-compatible (MinIO, Ceph) ou API multi-cloud | Médio |
| **SQS** | Alto (fila proprietária) | RabbitMQ, Kafka ou Redis Streams auto-geridos | Alto |
| **CloudWatch** | Médio | OpenTelemetry + Prometheus + Grafana (já usa Datadog) | Médio |
| **SSM** | Médio | HashiCorp Vault + Consul ou Kubernetes Secrets | Médio |

### Estratégia de Saída

1. **Contêineres primeiro**: Código já empacotado em Docker → portável para EKS, AKS, GKE
2. **PostgreSQL padrão**: Sem dependências proprietárias no banco
3. **Datadog + OpenTelemetry**: Observabilidade multi-cloud desde o início
4. **Terraform**: IaC multi-provider (AWS, GCP, Azure) → mesma base de código
5. **S3 API compatível**: MinIO ou Ceph como alternativa on-premises

## Como Executar

```bash
cd proposals/1-fargate
terraform init
terraform plan
terraform apply
```
