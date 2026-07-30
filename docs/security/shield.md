# AWS Shield

## O que é?
Serviço gerenciado de **proteção contra DDoS** (Distributed Denial of Service).

## Shield Standard (Grátis)

Proteção automática para todos os clientes AWS contra ataques de L3 (Network) e L4 (Transport):
- SYN Flood
- UDP Flood
- Reflection attacks
- Amazon Route 53 e CloudFront sempre protegidos

## Shield Advanced ($3.000/mês)

Proteção adicional:
- **Mitigação de ataques L7** (aplicação)
- **Cost protection**: créditos por custos extras durante ataques
- **DDoS Response Team (DRT)** 24/7
- **Health-based detection**: detecta ataques com base no health check do app
- **Detailed metrics**: relatórios de mitigação

## Configuração

```hcl
# Proteger ALB
resource "aws_shield_protection" "alb" {
  name         = "alb-protecao"
  resource_arn = aws_lb.app.arn
}

# Proteger CloudFront
resource "aws_shield_protection" "cloudfront" {
  name         = "cloudfront-protecao"
  resource_arn = aws_cloudfront_distribution.cdn.arn
}

# Proteger Route 53
resource "aws_shield_protection" "route53" {
  name         = "route53-protecao"
  resource_arn = "arn:aws:route53:::hostedzone/${aws_route53_zone.main.id}"
}

# Health check para detecção (Shield Advanced)
resource "aws_shield_protection_health_check_association" "app" {
  shield_protection_id = aws_shield_protection.alb.id
  health_check_arn     = aws_route53_health_check.api.arn
}
```

## Métricas de Ataque

```hcl
# CloudWatch metrics do Shield Advanced
resource "aws_cloudwatch_metric_alarm" "ddos_detected" {
  alarm_name          = "ddos-alb"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "DDoSDetected"
  namespace           = "AWS/DDoSProtection"
  period              = 300
  statistic           = "Sum"
  threshold           = 0

  dimensions = {
    ResourceArn = aws_lb.app.arn
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Em quais recursos ativar

| Recurso | Standard | Advanced |
|---|---|---|
| **CloudFront** | Grátis | Sim |
| **Route 53** | Grátis | Sim |
| **ALB / NLB / GLB** | Limitado | Sim |
| **EC2** | Não | Sim |
| **Elastic IP** | Não | Sim |

## Boas Práticas

- **Shield Advanced** essencial para aplicações críticas (e-commerce, bancos)
- **Health checks** do Route 53 + Shield para detecção de ataque
- **WAF + Shield** combinados para proteção completa (L3-L7)
- **Auto Scaling** para absorver picos durante ataque
- **CloudFront** na frente do ALB para filtragem de tráfego antes do origin
