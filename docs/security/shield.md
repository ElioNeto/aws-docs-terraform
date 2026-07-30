# AWS Shield

## O que é?

Shield protege sua aplicação contra ataques DDoS (Distributed Denial of Service). Dois níveis: Standard (grátis, incluso em toda conta AWS) e Advanced ($3.000/mês).

## Shield Standard (Grátis)

Proteção automática para todos os clientes AWS contra ataques de camadas 3 (Network) e 4 (Transport):

| Ataque | Proteção |
|---|---|
| SYN Flood | Automática |
| UDP Flood | Automática |
| Reflection/Amplification | Automática |
| ICMP Flood | Automática |
| Ataques > 3 Gbps | Detecta e mitiga |

**Cobertura:** CloudFront e Route 53 têm proteção total (são serviços globais da AWS). ALB, NLB e EC2 têm proteção parcial.

## Shield Advanced ($3.000/mês)

Proteção adicional para ataques maiores e mais sofisticados:

| Recurso | Descrição |
|---|---|
| **Mitigação L7** | Proteção contra ataques à aplicação (HTTP flood) |
| **Cost Protection** | Se um ataque aumentar seus custos (auto scaling, NAT), a AWS dá crédito |
| **DRT (DDoS Response Team)** | Time 24/7 de resposta a DDoS da AWS |
| **Health-based detection** | Detecta ataque monitorando health checks |
| **Métricas detalhadas** | Relatórios de mitigação por minuto |
| **Suporte Proactive** | Engenheiros da AWS entram em contato durante ataque |

### Quem precisa de Shield Advanced?

| Aplicação | Risco DDoS | Precisa de Advanced? |
|---|---|---|
| Site institucional (1k visitas/dia) | Baixo | Não |
| E-commerce (50k pedidos/dia) | Médio-Alto | Sim |
| Aplicação financeira | Alto | Sim |
| Jogo online | Muito alto | Sim |
| Landing page pessoal | Muito baixo | Não |

$3.000/mês vale para qualquer aplicação que perca > $36.000/ano se ficar offline por um ataque DDoS.

## Configuração

### Proteger recursos

```hcl
resource "aws_shield_protection" "alb" {
  name         = "alb-protecao"
  resource_arn = aws_lb.app.arn
}

resource "aws_shield_protection" "cloudfront" {
  name         = "cloudfront-protecao"
  resource_arn = aws_cloudfront_distribution.cdn.arn
}

resource "aws_shield_protection" "route53" {
  name         = "route53-protecao"
  resource_arn = "arn:aws:route53:::hostedzone/${aws_route53_zone.main.zone_id}"
}
```

### Health check para detecção (Shield Advanced)

```hcl
resource "aws_route53_health_check" "app" {
  fqdn              = "app.minhaempresa.com"
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30

  tags = { Name = "HC-App" }
}

resource "aws_shield_protection_health_check_association" "app" {
  shield_protection_id = aws_shield_protection.alb.id
  health_check_arn     = aws_route53_health_check.app.arn
}
```

### CloudWatch metrics do Shield Advanced

```hcl
resource "aws_cloudwatch_metric_alarm" "ddos_alb" {
  alarm_name          = "ddos-detectado-alb"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "DDoSDetected"
  namespace           = "AWS/DDoSProtection"
  period              = 60
  statistic           = "Sum"
  threshold           = 0

  dimensions = {
    ResourceArn = aws_lb.app.arn
  }

  alarm_actions = [aws_sns_topic.security.arn]
}
```

## WAF + Shield Combinados

| Camada | Ferramenta | Proteção |
|---|---|---|
| L3 (Network) | Shield Standard | SYN flood, UDP flood |
| L4 (Transport) | Shield Advanced | Ataques volumétricos |
| L7 (Application) | WAF | SQL injection, XSS, rate limiting |

Recomendação: **WAF + Shield Advanced** para proteção completa.

## Shell Script de Resposta a Ataque

```bash
#!/bin/bash
# detecta ataque e aciona mitigação

ALARM_NAME="ddos-detectado-alb"
ALB_ARN="arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/meu-alb/xxx"
WAF_ARN="arn:aws:wafv2:us-east-1:123456789012:regional/webacl/rate-limit/xxx"

# 1. Verificar alarme
aws cloudwatch describe-alarm-history \
  --alarm-name "$ALARM_NAME" \
  --start-time "$(date -d '-5 minutes' --utc +%Y-%m-%dT%H:%M:%SZ)" \
  --query 'AlarmHistory[?HistorySummary==`Threshold exceeded`] | length(@)'

# 2. Se detectado, ativar rate limit mais restritivo
aws wafv2 update-web-acl \
  --name rate-limit \
  --scope REGIONAL \
  --id $(echo $WAF_ARN | cut -d/ -f2) \
  --default-action Allow={} \
  --rules '[
    {
      "Name": "EmergencyRateLimit",
      "Priority": 1,
      "Action": { "Block": {} },
      "Statement": {
        "RateBasedStatement": {
          "Limit": 500,
          "AggregateKeyType": "IP"
        }
      }
    }
  ]'
```

## Preços

| Nível | Custo |
|---|---|
| Standard | Grátis |
| Advanced | $3.000/mês (por conta consolidada) |
| Data transfer (Advanced) | Grátis (não paga pelo tráfego mitigado) |
| DRT | Incluso |

## Boas Práticas

1. **Shield Advanced** para qualquer aplicação crítica (e-commerce, banco)
2. **CloudFront** na frente do ALB (filtra tráfego antes do origin, Shield mitiga na borda)
3. **Health checks** do Route 53 + Shield (detecção precoce)
4. **WAF + Shield** combinados (proteção L3-L7)
5. **Auto Scaling** para absorver picos (ajuda a mitigar ataques volumétricos)
6. **Teste** o plano de resposta a DDoS periodicamente
7. **Cost Protection** revisado (se o ataque escalar custos, solicite crédito)
