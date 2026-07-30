# AWS WAF (Web Application Firewall)

## O que é?
Firewall de aplicação web que **protege contra exploits** como SQL injection, XSS e DDoS.

## Características
- **Managed Rules:** Regras pré-configuradas (OWASP Top 10, bots)
- **Rate-based rules:** Bloqueia IPs com muitas requisições
- **IP sets:** Listas de IPs permitidos ou bloqueados
- **Geo-match:** Bloqueia por país
- **Integration:** CloudFront, ALB, API Gateway

## Casos de Uso
- Proteção contra SQL injection e XSS
- Rate limiting de APIs
- Bloqueio de bots maliciosos
- Geo-blocking para conteúdos regionais

## Exemplo Terraform

```hcl
resource "aws_wafv2_web_acl" "waf" {
  name        = "WAF-API-Prod"
  description = "WAF para API de producao"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  rule {
    name     = "AWSManagedRules"
    priority = 0

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name               = "AWSManagedRules"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "RateLimit"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = 2000
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name               = "RateLimit"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "BlockBadBots"
    priority = 2

    action {
      block {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesBotControlRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name               = "BlockBadBots"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name               = "WAF-API"
    sampled_requests_enabled   = true
  }
}

resource "aws_wafv2_web_acl_association" "alb" {
  resource_arn = aws_lb.app.arn
  web_acl_arn  = aws_wafv2_web_acl.waf.arn
}
```
