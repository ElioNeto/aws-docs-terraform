# AWS Step Functions

## O que é?
Serviço **serverless de orquestração** que coordena múltiplos serviços AWS em workflows.

## Características
- **Workflow types:** Standard (long-running, exactly-once) e Express (alta throughput)
- **States:** Task, Choice, Parallel, Map, Wait, Fail, Succeed
- **Integrations:** Lambda, SQS, SNS, ECS, DynamoDB, EMR, Glue
- **Error handling:** Retry, Catch, Timeouts
- **Visual workflow:** Console com gráfico interativo
- **Execution history:** Histórico detalhado por execução

## Casos de Uso
- Orquestração de processos de negócio
- Processamento de pedidos (validação -> pagamento -> entrega)
- Pipelines de dados (ETL orquestrado)
- Microservices coordination
- Processos com aprovação humana

## Exemplo Terraform

```hcl
resource "aws_sfn_state_machine" "pedidos" {
  name     = "workflow-pedidos"
  role_arn = aws_iam_role.step_functions.arn

  definition = jsonencode({
    Comment = "Workflow de processamento de pedidos"
    StartAt = "ProcessarPedido"
    States = {
      ProcessarPedido = {
        Type     = "Task"
        Resource = aws_lambda_function.processar_pedido.arn
        Next     = "ValidarPagamento"
        Retry = [
          {
            ErrorEquals = ["Lambda.ServiceException", "Lambda.AWSLambdaException"]
            IntervalSeconds = 2
            MaxAttempts     = 3
            BackoffRate     = 2
          }
        ]
        Catch = [
          {
            ErrorEquals = ["States.ALL"]
            Next        = "NotificarFalha"
          }
        ]
      }
      ValidarPagamento = {
        Type     = "Task"
        Resource = aws_lambda_function.validar_pagamento.arn
        Next     = "AprovarOuRejeitar"
      }
      AprovarOuRejeitar = {
        Type = "Choice"
        Choices = [
          {
            Variable = "$.status"
            StringEquals = "aprovado"
            Next = "ProcessarEntrega"
          }
        ]
        Default = "NotificarRejeicao"
      }
      ProcessarEntrega = {
        Type     = "Task"
        Resource = aws_lambda_function.agendar_entrega.arn
        End      = true
      }
      NotificarRejeicao = {
        Type     = "Task"
        Resource = aws_sns_topic.notificacoes.arn
        End      = true
      }
      NotificarFalha = {
        Type     = "Task"
        Resource = aws_lambda_function.notificar_erro.arn
        End      = true
      }
    }
  })

  tags = {
    Name = "StateMachine-Pedidos"
  }

  tracing_configuration {
    enabled = true
  }
}
```

## Best Practices

- **Idempotência:** Garanta que todas as tarefas (Lambda, Fargate, etc.) chamadas pela Step Function sejam idempotentes, para lidar com reexecuções.
- **Error Handling Robust:** Utilize `Retry` e `Catch` em todas as tarefas críticas para evitar falhas silenciosas do workflow.
- **Step Functions Express:** Para fluxos de alta frequência (milhares por segundo) com curta duração, use o tipo *Express* para reduzir custos significativamente.
- **Observabilidade:** Habilite o X-Ray para rastrear a execução através de diferentes serviços AWS.

## Troubleshooting

- **Estado travado:**
  - Verifique o histórico de execução (Execution History) para identificar qual tarefa falhou e por que o retry não resolveu.
- **Erros de permissão (IAM):**
  - Certifique-se de que a Role da Step Function tem permissão para invocar todos os recursos especificados na `definition`.
- **Payload excedido:**
  - Step Functions têm limite de payload (256 KB). Para grandes volumes de dados, passe apenas referências (ex: chave do S3) pelo workflow.

