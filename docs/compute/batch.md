# AWS Batch

## O que é?
Serviço para executar **cargas de trabalho em lote** em qualquer escala. Provisiona automaticamente as instâncias EC2 ou Fargate.

## Características
- **Job Definitions:** Define CPU, memória, imagem Docker
- **Job Queues:** Filas com prioridade
- **Compute Environments:** Gerenciado ou manual
- **Integração:** Step Functions, CloudWatch Events

## Casos de Uso
- Processamento financeiro (fechamento de lotes)
- Renderização de vídeo
- Simulações científicas
- Processamento de dados em lote

## Exemplo Terraform

```hcl
resource "aws_batch_compute_environment" "batch" {
  compute_environment_name = "meu-batch-env"
  service_role            = aws_iam_role.batch_role.arn
  type                    = "MANAGED"

  compute_resources {
    type           = "EC2"
    min_vcpus      = 0
    max_vcpus      = 256
    desired_vcpus  = 0
    instance_type  = ["c5.large", "c5.xlarge"]
    subnet_ids     = ["subnet-01234567"]
    security_group_ids = ["sg-01234567"]
    instance_role  = aws_iam_instance_profile.ecs_instance.arn
  }
}

resource "aws_batch_job_queue" "queue" {
  name     = "fila-processamento"
  state    = "ENABLED"
  priority = 10
  compute_environment_order {
    order               = 1
    compute_environment = aws_batch_compute_environment.batch.arn
  }
}

resource "aws_batch_job_definition" "job" {
  name = "job-processa-dados"
  type = "container"

  container_properties = jsonencode({
    image = "my-ecr-repo/processador:latest"
    vcpus = 2
    memory = 2048
    command = ["python", "main.py"]
  })
}
```
