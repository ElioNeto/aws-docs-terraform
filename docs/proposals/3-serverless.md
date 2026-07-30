# Proposta 3: Serverless Lambda + API Gateway

**Diretório Terraform:** `proposals/3-serverless/`

## Arquitetura

<div class="diagram-container">

![Diagrama de Arquitetura - Serverless Lambda](../assets/diagrams/3-serverless.svg)

</div>
```mermaid
graph TB
    subgraph "DNS & CDN"
        R53["Route 53"]
        CF_ADMIN["CloudFront<br/>admin.*"]
        CF_PUBLIC["CloudFront<br/>app.*"]
    end

    subgraph "Frontends (S3 Static)"
        S3_ADMIN["S3 Bucket Admin<br/>React Build"]
        S3_PUBLIC["S3 Bucket Public<br/>React Build"]
    end

    subgraph "API Layer"
        GW["API Gateway HTTP<br/>CORS habilitado"]
    end

    subgraph "Lambda Functions"
        API_LAMBDA["API Handler<br/>Python 3.12<br/>512MB / 30s"]
        WORKERS["Workers<br/>Python 3.12<br/>50 concorrências<br/>1024MB / 300s"]
        SCRAPERS["Scrapers<br/>Python 3.12<br/>20 concorrências<br/>512MB / 180s"]
        SCHED["Scheduler<br/>EventBridge Trigger<br/>Rate: 15min"]
        DD_FORWARDER["Datadog Forwarder<br/>(opcional)"]
    end

    subgraph "Event & Queue"
        EB["EventBridge<br/>Scheduler"]
        SQS_W["SQS Worker Queue"]
        SQS_S["SQS Scraper Queue"]
        DLQ["SQS DLQ"]
    end

    subgraph "Database"
        AURORA["Aurora Serverless v2<br/>PostgreSQL 16<br/>0.5 - 64 ACUs"]
    end

    subgraph "Storage"
        S3_DATA["S3 Data Lake"]
        S3_SCRAPER["S3 Scraper Output"]
    end

    subgraph "Observabilidade"
        CW["CloudWatch<br/>Logs + Metrics + Alarms"]
        SNS["SNS Alerts<br/>Email"]
        DASH["CloudWatch Dashboard<br/>Cross-service"]
    end

    subgraph "Gerenciamento"
        SSM["SSM Parameter Store<br/>/serverless-stack/*"]
        IAM["IAM Role<br/>Lambda Execution<br/>S3 + SQS + DynamoDB"]
        DDB["DynamoDB State<br/>PAY_PER_REQUEST"]
    end

    R53 --> CF_ADMIN
    R53 --> CF_PUBLIC
    CF_ADMIN --> S3_ADMIN
    CF_PUBLIC --> S3_PUBLIC
    S3_ADMIN --> GW
    S3_PUBLIC --> GW
    GW --> API_LAMBDA
    EB --> SCHED
    SCHED --> SQS_W
    SCHED --> SQS_S
    SQS_W --> WORKERS
    SQS_S --> SCRAPERS
    WORKERS --> DLQ
    WORKERS --> AURORA
    WORKERS --> S3_DATA
    WORKERS --> DDB
    SCRAPERS --> S3_SCRAPER
    API_LAMBDA --> AURORA
    API_LAMBDA --> DDB
    ALL_LAMBDAS --> CW
    CW --> SNS
    ALL_LAMBDAS --> SSM
    ALL_LAMBDAS --> IAM
    ALL_LAMBDAS --> DD_FORWARDER

    subgraph ALL_LAMBDAS [All Lambdas]
        API_LAMBDA
        WORKERS
        SCRAPERS
        SCHED
    end
```

## Componentes

### Frontends (S3 + CloudFront)
- Build React hospedado em S3 com Website Hosting
- CloudFront com HTTPS, geo-restrição, custom domain
- Cache em edge locations (baixa latência global)
- Error page customizado (SPA routing)

### API Gateway HTTP
- Rotas `ANY /{proxy+}` -> Lambda
- CORS configurado para os domínios dos frontends
- Auto-deploy habilitado
- Access logs no CloudWatch

### Lambda Workers (50 concorrências)
- 1 função Lambda com 50 reserved concurrency
- Trigger via SQS (batch 10 mensagens)
- Limite de 15 minutos, 1024MB RAM
- VPC configurada para acesso ao RDS

### Scheduler (EventBridge)
- Regra EventBridge `rate(15 minutes)`
- Dispara Lambda Scheduler que popula filas
- Lê targets do SSM Parameter Store

### Aurora Serverless v2
- Escala automática de 0.5 a 64 ACUs
- Paga apenas pelo que usa
- Ideal para cargas variáveis

## Prós e Contras

**Prós**
- Zero gerenciamento de servidores
- Pagamento por execução (custo sob demanda)
- Escala instantânea (milhares de execuções)
- Menor TCO para tráfego baixo/médio

**Contras**
- Timeout de 15 minutos (Lambda)
- Cold start (especialmente em VPC)
- Limite de 10GB de memória
- Debugging mais complexo

## Mitigação de Vendor Lock-in

| Serviço AWS | Risco | Alternativa | Esforço |
|---|---|---|---|
| **Lambda** | Muito alto (runtime proprietário) | OpenFaaS, Knative, OpenWhisk, Fission | Alto |
| **API Gateway** | Alto | Kong, APISIX, Traefik, NGINX + função | Alto |
| **CloudFront** | Alto | Cloudflare, Fastly, Akamai (DNS-level) | Médio |
| **Aurora Serverless** | Médio | PostgreSQL padrão com pgBouncer + auto-scaling | Médio |
| **EventBridge** | Alto | Apache Airflow, Prefect, Dagster | Alto |
| **SQS** | Alto | Redis Streams, RabbitMQ, Kafka | Alto |

### Abordagem Cloud-Agnostic com Serverless

Embora serverless seja inerentemente proprietário, é possível reduzir o lock-in:

1. **Frameworks multi-cloud**: [Serverless Framework](https://serverless.com), [SST](https://sst.dev), [AWS SAM](https://aws.amazon.com/serverless/sam/) → abstraem provedor
2. **Container Image para Lambda**: Código empacotado em Docker → portável para ECS, EKS, Cloud Run
3. **API Gateway → NGINX + Lambda**: Alternativa híbrida mantendo porta de saída
4. **Open Standards**: OpenAPI 3.0, CloudEvents, OpenTelemetry
5. **S3 como barramento universal**: Dados em formato aberto (Parquet, JSON, CSV)

### Estratégia de Saída

1. **Fase 1**: Extrair lógica de negócio para bibliotecas Python padrão (desacoplar do runtime Lambda)
2. **Fase 2**: Mover para contêineres em ECS (mesmo código, API compatível)
3. **Fase 3**: Migrar para EKS ou GCP Cloud Run se necessário
4. **Banco**: PostgreSQL puro sem extensões proprietárias Aurora

## Como Executar

```bash
cd proposals/3-serverless
terraform init
terraform plan
terraform apply
```
