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
