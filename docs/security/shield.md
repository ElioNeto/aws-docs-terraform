# AWS Shield

## O que é?
Serviço gerenciado de **proteção contra DDoS** (Distributed Denial of Service).

## Características
- **Shield Standard:** Gratuito, proteção contra ataques L3/L4
- **Shield Advanced:** US$ 3.000/mês, proteção avançada, suporte DDoS 24/7
- **Cost protection:** Créditos por custos com scaling durante ataques
- **Health-based detection:** Detecta ataques a nível de aplicação
- **Integration:** CloudFront, Route 53, ALB, Global Accelerator

## Casos de Uso
- Proteção de aplicações críticas contra DDoS
- Sites de e-commerce e banking
- Jogos online com tráfego global
- Qualquer aplicação exposta à internet

## Exemplo Terraform

```hcl
resource "aws_shield_protection" "app_lb" {
  name         = "ALB-Protecao"
  resource_arn = aws_lb.app.arn
}

resource "aws_shield_protection_health_check_association" "health" {
  shield_protection_id = aws_shield_protection.app_lb.id
  health_check_arn     = aws_route53_health_check.api.arn
}
```
