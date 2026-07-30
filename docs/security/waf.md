# AWS WAF (Web Application Firewall)

## O que é?
Firewall de aplicação web que protege contra exploits como SQL injection, XSS e DDoS. Integra com CloudFront, ALB e API Gateway.

## Managed Rule Groups

| Grupo | Proteção |
|---|---|
| **AWSManagedRulesCommonRuleSet** | OWASP Top 10 (SQLi, XSS, LFI, RFI) |
| **AWSManagedRulesSQLiRuleSet** | SQL injection específico |
| **AWSManagedRulesAmazonIpReputationList** | IPs maliciosos conhecidos |
| **AWSManagedRulesAnonymousIpList** | VPN, Proxy, Tor |
| **AWSManagedRulesBotControlRuleSet** | Bots (bom = permitir, malicioso = bloquear) |
| **AWSManagedRulesKnownBadInputsRuleSet** | Padrões de ataque conhecidos |

## WAF no ALB (Regional)

```hcl
resource "aws_wafv2_web_acl" "waf" {
  name        = "waf-producao"
  description = "WAF para aplicação de produção"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  # Regra 1: AWS Managed Rules (OWASP Top 10)
  rule {
    name     = "AWS-AWSManagedRulesCommonRuleSet"
    priority = 1

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"

        # Exceção para regras específicas
        excluded_rule {
          name = "SizeRestrictions_BODY"
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRulesCommon"
      sampled_requests_enabled   = true
    }
  }

  # Regra 2: Rate limiting (1000 req/5 min por IP)
  rule {
    name     = "RateLimit"
    priority = 2

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = 1000
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "RateLimit"
      sampled_requests_enabled   = true
    }
  }

  # Regra 3: Bloquear bots maliciosos
  rule {
    name     = "AWSManagedRulesBotControl"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesBotControlRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "BotControl"
      sampled_requests_enabled   = true
    }
  }

  # Regra 4: IP blocklist customizada
  rule {
    name     = "BlockBadIPs"
    priority = 4

    action {
      block {}
    }

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.bad_ips.arn
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "BlockBadIPs"
      sampled_requests_enabled   = true
    }
  }

  # Regra 5: Geo-block (apenas Brasil e Portugal)
  rule {
    name     = "GeoBlock"
    priority = 5

    action {
      block {}
    }

    statement {
      not_statement {
        statement {
          geo_match_statement {
            country_codes = ["BR", "PT", "US"]
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "GeoBlock"
      sampled_requests_enabled   = true
    }
  }

  # Custom headers para logging
  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "WAF-Main"
    sampled_requests_enabled   = true
  }

  tags = { Name = "WAF-Producao" }
}

# IP Set para blocklist
resource "aws_wafv2_ip_set" "bad_ips" {
  name        = "bad-ips"
  scope       = "REGIONAL"
  ip_address_version = "IPV4"
  addresses = [
    "192.0.2.0/24",
    "198.51.100.0/24"
  ]
}

# Associação com ALB
resource "aws_wafv2_web_acl_association" "alb" {
  resource_arn = aws_lb.app.arn
  web_acl_arn  = aws_wafv2_web_acl.waf.arn
}
```

## WAF no CloudFront (Global)

```hcl
resource "aws_wafv2_web_acl" "cloudfront_waf" {
  name        = "waf-cloudfront"
  description = "WAF para CloudFront"
  scope       = "CLOUDFRONT"

  default_action {
    allow {}
  }

  rule {
    name     = "AWSManagedRulesCommonRuleSet"
    priority = 0
    override_action { none {} }
    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "CFRules"
      sampled_requests_enabled   = true
    }
  }
}

resource "aws_wafv2_web_acl_association" "cloudfront" {
  resource_arn = aws_cloudfront_distribution.cdn.arn
  web_acl_arn  = aws_wafv2_web_acl.cloudfront_waf.arn
}
```

## Regras Customizadas

```hcl
# Bloquear header específico
resource "aws_wafv2_web_acl" "waf" {
  rule {
    name     = "BlockBadHeader"
    priority = 6

    action {
      block {}
    }

    statement {
      byte_match_statement {
        field_to_match {
          single_header {
            name = "x-bad-header"
          }
        }
        positional_constraint = "EXACTLY"
        search_string         = "malicious"
        text_transformations {
          priority = 0
          type     = "NONE"
        }
      }
    }
  }

  # Bloquear query string com SQL injection
  rule {
    name     = "BlockSQLiURI"
    priority = 7

    action {
      block {}
    }

    statement {
      byte_match_statement {
        field_to_match {
          uri_path {}
        }
        positional_constraint = "CONTAINS"
        search_string         = "DROP TABLE"
        text_transformations {
          priority = 0
          type     = "LOWERCASE"
        }
      }
    }
  }
}
```

## Logging

```hcl
resource "aws_wafv2_web_acl_logging_configuration" "logging" {
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]
  resource_arn            = aws_wafv2_web_acl.waf.arn

  redacted_fields {
    single_header {
      name = "authorization"
    }
  }
}

resource "aws_cloudwatch_log_group" "waf" {
  name              = "aws-waf-logs-producao"
  retention_in_days = 30
}
```

## Preços

| Recurso | Custo |
|---|---|
| **Web ACL** | $5.00/mês |
| **Regra** | $1.00/mês |
| **1M requests** | $0.60 |
| **Bot Control** | $10.00/mês + $1.00/1M requests |
| **CAPTCHA** | $0.30/1K challenges |

## Boas Práticas

- **Sempre use Managed Rules** (OWASP + Bot Control) antes de criar regras customizadas
- **Rate limiting** baseado na capacidade da aplicação (comece com 1000 req/5min)
- **Geo-block** se o público for regional (reduz ataques de fora)
- **Logging** + S3/Athena para análise de padrões de ataque
- **Testing mode** (`override_action { count {} }`) antes de ativar block
- **WAF no CloudFront** protege antes do tráfego chegar na AWS
- **Redacted fields** para não vazar dados sensíveis nos logs
