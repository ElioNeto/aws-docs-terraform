# AWS Batch

## O que é?

AWS Batch executa cargas de trabalho em lote em qualquer escala. Você define uma job definition (imagem Docker, vCPU, memória), enfileira os jobs, e o Batch provisiona e gerencia os recursos computacionais automaticamente — EC2 On-Demand, SPOT, ou Fargate.

Diferente de EC2 puro (você gerencia ASG) ou Lambda (limitado a 15 min), o Batch é o meio termo: provisiona infra mas você não gerencia servidores individualmente.

## Arquitetura

```mermaid
graph LR
    submit["Job Submission<br/>API / CLI / SDK"] --> queue["Job Queue<br/>(fila com prioridade)"]
    queue --> ce["Compute Environment<br/>(EC2 / Fargate / SPOT)"]
    ce --> job["Job<br/>(container + vCPU + memória)"]
    job --> log["CloudWatch Logs"]
    job --> s3["S3 Output"]
```

## Componentes

### Compute Environment

Onde os jobs rodam. Pode ser MANAGED (AWS gerencia) ou UNMANAGED (você gerencia).

| Tipo | Lançamento | Custo | Uso |
|---|---|---|---|
| **EC2 On-Demand** | AWS cria instâncias | Preço EC2 cheio | Workloads previsíveis, produção estável |
| **EC2 SPOT** | AWS cria instâncias SPOT | 60-90% de desconto | Batch por definição — ideal |
| **Fargate** | AWS gerencia contêiner (sem EC2) | Preço Fargate | Sem precisar de SO personalizado |

```hcl
resource "aws_batch_compute_environment" "spot" {
  compute_environment_name = "batch-spot-large"
  type                     = "MANAGED"
  service_role             = aws_iam_role.batch.arn

  compute_resources {
    type                 = "SPOT"
    allocation_strategy  = "SPOT_CAPACITY_OPTIMIZED"
    min_vcpus            = 0
    max_vcpus            = 512
    desired_vcpus        = 0
    instance_type        = ["c5.large", "c5.xlarge", "c5.2xlarge", "m5.large", "r5.large"]
    bid_percentage       = 100  # paga até 100% do On-Demand (evita interrupção)
    
    subnet_ids           = var.private_subnet_ids
    security_group_ids   = [aws_security_group.batch.id]
    instance_role        = aws_iam_instance_profile.ecs_batch.arn

    tags = { Name = "batch-spot" }
  }

  tags = { Name = "Batch-Producao" }
}
```

**Allocation Strategies:**

| Estratégia | Descrição |
|---|---|
| `BEST_FIT` | Escolhe instância mais barata que atende ao job (ignora disponibilidade) |
| `BEST_FIT_PROGRESSIVE` | Como BEST_FIT, mas escala progressivamente |
| `SPOT_CAPACITY_OPTIMIZED` | Pool com maior capacidade SPOT disponível (menos interrupção) |
| `SPOT_PRICE_CAPACITY_OPTIMIZED` | Equilíbrio entre preço e capacidade |

**Sempre use `SPOT_CAPACITY_OPTIMIZED`** para minimizar interrupções.

### Job Queue

Fileira de jobs com prioridade. Jobs de prioridade mais alta executam primeiro.

```hcl
resource "aws_batch_job_queue" "main" {
  name     = "fila-principal"
  state    = "ENABLED"
  priority = 10  # maior prioridade = executa primeiro

  compute_environment_order {
    order               = 1  # tenta primeiro
    compute_environment = aws_batch_compute_environment.spot.arn
  }

  compute_environment_order {
    order               = 2  # fallback
    compute_environment = aws_batch_compute_environment.on_demand.arn
  }
}
```

### Job Definition

O "template" do job — imagem, vCPU, memória, comando, variáveis de ambiente.

```hcl
resource "aws_batch_job_definition" "etl" {
  name = "job-etl-diario"
  type = "container"

  container_properties = jsonencode({
    image = "${aws_ecr_repository.etl.repository_url}:latest"
    vcpus = 4
    memory = 16384
    command = ["python", "etl.py", "--date", "Ref::date"]
    
    environment = [
      { name = "S3_INPUT",  value = aws_s3_bucket.input.bucket },
      { name = "S3_OUTPUT", value = aws_s3_bucket.output.bucket },
      { name = "DB_HOST",   value = aws_rds_cluster.aurora.endpoint },
    ]

    # Secrets (fica no Secrets Manager, não mostra no log)
    secrets = [
      { name = "DB_PASSWORD", valueFrom = aws_secretsmanager_secret.db.arn }
    ]

    # Montagem EFS (se precisar de sistema de arquivos compartilhado)
    volumes = [
      {
        name = "shared"
        efs_volume_configuration {
          file_system_id = aws_efs_file_system.shared.id
        }
      }
    ]
    mount_points = [
      { sourceVolume = "shared", containerPath = "/data", readOnly = false }
    ]

    # Resource requirements
    resource_requirements = [
      { type = "VCPU",    value = "4" },
      { type = "MEMORY",  value = "16384" },
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.batch.name
        "awslogs-region"        = "us-east-1"
        "awslogs-stream-prefix" = "etl"
      }
    }
  })

  tags = { Name = "JobDefinition-ETL" }
}
```

### Job Definition — Parâmetros

Use `Ref::param_name` para passar parâmetros na submissão:

```hcl
command = ["script.sh", "--date", "Ref::date"]
```

No envio:

```bash
aws batch submit-job \
  --job-name etl-2024-01-01 \
  --job-queue fila-principal \
  --job-definition job-etl-diario \
  --parameters date=2024-01-01
```

## Tipos de Job

### Job Simples

Um container, uma execução:

```bash
aws batch submit-job \
  --job-name "processa-arquivo" \
  --job-queue "fila-principal" \
  --job-definition "job-processa"
```

### Array Job (Paralelo)

Executa N cópias do mesmo job em paralelo. Cada um recebe um índice (`AWS_BATCH_JOB_ARRAY_INDEX`).

```bash
aws batch submit-job \
  --job-name "batch-100-arquivos" \
  --job-queue "fila-principal" \
  --job-definition "job-processa-arquivo" \
  --array-properties size=100 \
  --parameters input_file="s3://bucket/dados/file_"
```

No código:

```python
import os
index = int(os.environ["AWS_BATCH_JOB_ARRAY_INDEX"])
input_file = f"/data/file_{index}"
```

### Job com Dependências

Executa um job após outro:

```bash
job1=$(aws batch submit-job --job-name "etl-parte1" --job-queue "fila" --job-definition "job-etl" --query jobId --output text)

aws batch submit-job \
  --job-name "etl-parte2" \
  --job-queue "fila" \
  --job-definition "job-etl" \
  --depends-on jobId=$job1
```

### Job com Step Functions

```json
{
  "StartAt": "ProcessarLotes",
  "States": {
    "ProcessarLotes": {
      "Type": "Task",
      "Resource": "arn:aws:states:::batch:submitJob.sync",
      "Parameters": {
        "JobName": "ETL-Diario",
        "JobQueue": "arn:aws:batch:us-east-1:123456789012:job-queue/fila-principal",
        "JobDefinition": "arn:aws:batch:us-east-1:123456789012:job-definition/job-etl:1",
        "Parameters": { "date.$": "$.date" }
      },
      "Next": "Notificar",
      "Catch": [
        { "ErrorEquals": ["States.ALL"], "Next": "TratarErro" }
      ]
    },
    "Notificar": { "Type": "Succeed" },
    "TratarErro": { "Type": "Fail" }
  }
}
```

## Job Scheduling (EventBridge)

```hcl
# Agendar job diário
resource "aws_cloudwatch_event_rule" "daily_batch" {
  name                = "batch-etl-diario"
  description         = "Executa ETL diariamente às 3h"
  schedule_expression = "cron(0 3 * * ? *)"
}

resource "aws_cloudwatch_event_target" "batch" {
  rule     = aws_cloudwatch_event_rule.daily_batch.name
  arn      = "arn:aws:batch:us-east-1:123456789012:job-queue/fila-principal"
  role_arn = aws_iam_role.eventbridge_batch.arn

  batch_target {
    job_definition = "job-etl-diario:1"
    job_name       = "ETL-Diario"
    array_size     = 10
  }
}
```

## Diferenças: Batch vs Lambda vs ECS

| Característica | **AWS Batch** | **Lambda** | **ECS Fargate** |
|---|---|---|---|
| **Tempo máximo** | Ilimitado | 15 min | Ilimitado |
| **vCPU máximo** | Ilimitado (compute environment) | 6 (10 GB) | 16 (Fargate) |
| **Memória máxima** | Ilimitado | 10.240 MB | 120 GB |
| **GPU** | Sim (EC2) | Não | Sim |
| **Spot** | Nativo | Não | Fargate Spot |
| **Custo por execução** | Só EC2 (preço spot) | $/GB-s | $/vCPU-hora |
| **Array job** | Nativo | Manual (passos separados) | Manual |
| **Dependências** | Nativo | Step Functions | Step Functions |
| **Cold start** | ~30s (EC2) | ~200ms-5s | ~10s (Fargate) |
| **Ideal para** | ETL, ML, processamento | APIs, eventos leves | Microservices, web apps |

## Preços

O Batch **não cobra nada extra**. Você paga apenas pelos recursos que usa:

| Recurso | Custo |
|---|---|
| **EC2 On-Demand** | Preço EC2 padrão |
| **EC2 SPOT** | 60-90% de desconto |
| **Fargate** | Preço Fargate padrão ($0.04048/vCPU-hora + $0.004445/GB-hora) |
| **EBS volumes** | Preço EBS padrão |
| **API Batch** | Grátis |

### Exemplo: 10 jobs de 4 vCPU / 16 GB, 1 hora cada, spot

```
Spot c5.xlarge (4 vCPU): ~$0.085/hora × 10 = $0.85 total
Batch API: grátis
Total: ~$0.85
```

Mesmo job em Lambda (4 vCPU / 16 GB — não cabe, máximo 10 GB / 6 vCPU):
Lambda não consegue executar este job (limite de 15 min + 10 GB de memória).

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "batch_pending" {
  alarm_name          = "batch-jobs-pendentes"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "PendingJobs"
  namespace           = "AWS/Batch"
  period              = 300
  statistic           = "Sum"
  threshold           = 50

  dimensions = {
    JobQueue = aws_batch_job_queue.main.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Boas Práticas Consolidadas

1. **SEMPRE use SPOT** — Batch é a carga de trabalho perfeita para spot (fault-tolerant por definição)
2. **Allocation strategy = SPOT_CAPACITY_OPTIMIZED** — menos interrupções
3. **Múltiplos tipos de instância** no compute environment — se um tipo não tem spot, outro pode ter
4. **Bid percentage = 100%** — paga o preço cheio do spot (raramente chega a 100%, mas evita interrupção)
5. **Array jobs** para processamento paralelo independente (1000+ itens)
6. **Job timeouts** — evita jobs presos consumindo recursos
7. **CloudWatch Logs** em todas as job definitions
8. **Step Functions** para orquestração complexa (Branch, Retry, Wait)
9. **Fargate** se você não quer gerenciar AMI/patches de SO
10. **Teste de interrupção SPOT**: desenhe seus jobs para salvar checkpoint frequente e continuar de onde parou
