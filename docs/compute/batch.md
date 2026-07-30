# AWS Batch

## O que é?
Serviço para executar **cargas de trabalho em lote** em escala. Provisiona automaticamente instâncias EC2 ou Fargate para processamento.

## Compute Environments

| Tipo | Gerenciamento | Instâncias | Custo |
|---|---|---|---|
| **MANAGED (EC2)** | AWS gerencia | On-Demand + Spot | $$$ |
| **MANAGED (Fargate)** | AWS gerencia | Fargate | $$ |
| **UNMANAGED** | Você gerencia | EC2 existentes | Variável |

## Configuração Completa

```hcl
# Compute Environment com SPOT
resource "aws_batch_compute_environment" "batch" {
  compute_environment_name = "batch-spot-env"
  service_role            = aws_iam_role.batch_service.arn
  type                    = "MANAGED"

  compute_resources {
    type           = "SPOT"
    allocation_strategy = "SPOT_CAPACITY_OPTIMIZED"
    min_vcpus      = 0
    max_vcpus      = 256
    desired_vcpus  = 0
    instance_type  = ["c5.large", "c5.xlarge", "c5.2xlarge", "r5.large"]

    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.batch.id]
    instance_role      = aws_iam_instance_profile.ecs_instance.arn

    # Spot bid (padrão = On-Demand price)
    bid_percentage = 100

    tags = { Name = "Batch-SPOT" }
  }
}

# Job Queue
resource "aws_batch_job_queue" "main" {
  name     = "fila-processamento"
  state    = "ENABLED"
  priority = 10

  compute_environment_order {
    order               = 1
    compute_environment = aws_batch_compute_environment.batch.arn
  }
}

# Job Definition
resource "aws_batch_job_definition" "scraper" {
  name = "job-scraper"
  type = "container"

  container_properties = jsonencode({
    image = "${aws_ecr_repository.app.repository_url}:latest"
    vcpus = 2
    memory = 4096
    command = ["python", "scraper.py"]
    environment = [
      { name = "S3_OUTPUT", value = aws_s3_bucket.scraper.bucket }
    ]
    executionRoleArn = aws_iam_role.batch_execution.arn
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group" = aws_cloudwatch_log_group.batch.name
        "awslogs-region" = "us-east-1"
      }
    }
  })
}

# Job Definition (Array Job - paralelo)
resource "aws_batch_job_definition" "array" {
  name = "job-array-process"
  type = "container"

  container_properties = jsonencode({
    image = "processor:latest"
    vcpus = 1
    memory = 2048
    command = ["python", "process.py", "Ref::input_file"]
  })
}
```

## Submissão de Jobs

```python
import boto3

batch = boto3.client("batch")

# Job simples
batch.submit_job(
    jobName="scraper-diario",
    jobQueue="fila-processamento",
    jobDefinition="job-scraper",
)

# Array job (100 tarefas paralelas)
batch.submit_job(
    jobName="batch-processamento",
    jobQueue="fila-processamento",
    jobDefinition="job-array-process",
    arrayProperties={"size": 100},
    parameters={"input_file": "data/file_"},
)

# Job com Step Functions
```

## Integração com Step Functions

```json
{
  "StartAt": "SubmitJob",
  "States": {
    "SubmitJob": {
      "Type": "Task",
      "Resource": "arn:aws:states:::batch:submitJob.sync",
      "Parameters": {
        "JobName": "ProcessamentoBatch",
        "JobQueue": "arn:aws:batch:us-east-1:123456789012:job-queue/fila",
        "JobDefinition": "arn:aws:batch:us-east-1:123456789012:job-definition/job"
      },
      "End": true
    }
  }
}
```

## Preços

| Recurso | Custo |
|---|---|
| **EC2 (On-Demand)** | Preço EC2 padrão |
| **EC2 (Spot)** | 60-90% de desconto |
| **Fargate** | Preço Fargate padrão |
| **Batch** | Sem custo adicional (só compute) |

## Boas Práticas

- **Sempre use SPOT** para batch — 70% mais barato
- **Array jobs** para processamento paralelo independente
- **Job timeouts** configurados (evita jobs presos)
- **CloudWatch Logs** para cada job definition
- **DLQ** para jobs que falham
- **Step Functions** para orquestração de jobs encadeados
- **Allocation strategy**: `SPOT_CAPACITY_OPTIMIZED` para menor chance de interrupção
- **Bid percentage**: 100% para evitar interrupções em troca de preço cheio
