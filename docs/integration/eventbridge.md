# Amazon EventBridge

## O que é?
**Barramento de eventos** serverless para conectar aplicações usando eventos.

## Características
- **EventBus:** Barramento padrão, customizado e SaaS partners
- **Rules:** Roteamento baseado em padrão de evento
- **Schema Registry:** Descoberta e validação de schemas
- **Pipes:** Conecta sources a targets com transformação
- **Scheduler:** Agendamento de eventos (cron/rate)
- **Integration:** 200+ sources incluindo SaaS (Zendesk, Shopify, Datadog)

## Casos de Uso
- Integração entre microsserviços via eventos
- Reação a mudanças de estado de recursos AWS
- Agendamento de tarefas (cron jobs serverless)
- Pipeline de eventos de negócio
- Integração com SaaS

## Exemplo Terraform

```hcl
resource "aws_cloudwatch_event_rule" "daily_report" {
  name                = "daily-report"
  schedule_expression = "cron(0 8 * * ? *)"
}

resource "aws_cloudwatch_event_target" "lambda" {
  rule      = aws_cloudwatch_event_rule.daily_report.name
  target_id = "RunReport"
  arn       = aws_lambda_function.gerar_relatorio.arn
}

resource "aws_cloudwatch_event_rule" "ec2_state" {
  name        = "ec2-state-change"
  description = "Captura mudanças de estado de instancias EC2"

  event_pattern = jsonencode({
    source      = ["aws.ec2"]
    detail_type = ["EC2 Instance State-change Notification"]
    detail = {
      state = ["running", "stopped", "terminated"]
    }
  })
}

resource "aws_cloudwatch_event_target" "sns_notify" {
  rule      = aws_cloudwatch_event_rule.ec2_state.name
  target_id = "NotifyAdmins"
  arn       = aws_sns_topic.alerts.arn
}
```

## Best Practices

- **Schema Registry:** Utilize o Schema Registry para documentar e versionar eventos, facilitando a integração entre equipes e evitando quebras contratuais.
- **Event Filtering:** Use filtros de eventos nas regras (Rules) para garantir que targets só processem os eventos que lhes interessam, reduzindo carga inútil.
- **Dead Letter Queues:** Configure DLQs (SQS) em targets do EventBridge para capturar eventos que falharam na entrega, garantindo rastreabilidade e possibilidade de reprocessamento.
- **Pipes:** Utilize *EventBridge Pipes* para integrações simples entre fontes e alvos, quando transformações de dados forem necessárias antes do processamento.

## Troubleshooting

- **Eventos não atingem o target:**
  - Verifique se o *Event Pattern* na regra corresponde exatamente à estrutura do evento enviado.
  - Teste o filtro com a funcionalidade "Send test event" no console.
- **Falhas de permissão:**
  - Verifique se o recurso de destino possui uma *Resource-based Policy* permitindo que o EventBridge (`events.amazonaws.com`) invoque o alvo (ex: Lambda, SQS).
- **Eventos duplicados:**
  - O EventBridge garante entrega *at-least-once*. Certifique-se de que seus consumidores sejam idempotentes.

