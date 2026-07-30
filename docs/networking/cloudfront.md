# Amazon CloudFront

## O que é?
**CDN (Content Delivery Network)** global que distribui conteúdo com baixa latência. 600+ pontos de presença (Edge Locations) mundialmente.

## Origens Suportadas

| Origem | Uso |
|---|---|
| **S3** | Conteúdo estático, sites, downloads |
| **ALB / EC2** | Conteúdo dinâmico, APIs |
| **MediaStore / MediaPackage** | Streaming de vídeo |
| **HTTP customizado** | Qualquer servidor HTTP |

## Distribuição Completa (S3 + ALB)

```hcl
resource "aws_cloudfront_distribution" "cdn" {
  enabled             = true
  is_ipv6_enabled     = true
  price_class         = "PriceClass_100"  # América do Norte + Europa
  default_root_object = "index.html"

  # Origin 1: S3 (conteúdo estático)
  origin {
    domain_name = aws_s3_bucket.site.bucket_regional_domain_name
    origin_id   = "S3-Static"

    origin_access_control {
      origin_access_control_id = aws_cloudfront_origin_access_control.oac.id
    }
  }

  # Origin 2: ALB (conteúdo dinâmico)
  origin {
    domain_name = aws_lb.app.dns_name
    origin_id   = "ALB-Dynamic"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Cache behavior: static content
  default_cache_behavior {
    target_origin_id = "S3-Static"
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    viewer_protocol_policy = "redirect-to-https"
    compress               = true

    # Cache control: 1 dia no edge, 7 dias no origin
    min_ttl     = 0
    default_ttl = 86400     # 1 dia
    max_ttl     = 604800    # 7 dias

    forwarded_values {
      query_string = false
      cookies { forward = "none" }
    }
  }

  # Cache behavior: API calls
  ordered_cache_behavior {
    path_pattern     = "/api/*"
    target_origin_id = "ALB-Dynamic"

    allowed_methods  = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods   = ["GET", "HEAD", "OPTIONS"]
    viewer_protocol_policy = "https-only"
    compress = true

    # API: sem cache ou cache mínimo
    min_ttl     = 0
    default_ttl = 0
    max_ttl     = 10

    forwarded_values {
      query_string = true
      headers      = ["Authorization", "Origin"]
      cookies {
        forward = "all"
      }
    }
  }

  # SPA routing (404 → index.html)
  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  # Geo-restrição
  restrictions {
    geo_restriction {
      restriction_type = "whitelist"
      locations        = ["US", "BR", "PT", "ES"]
    }
  }

  # HTTPS
  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate.site.arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  aliases = ["www.minhaempresa.com.br", "minhaempresa.com.br"]

  tags = { Name = "CDN-Principal" }
}

# Origin Access Control (para S3)
resource "aws_cloudfront_origin_access_control" "oac" {
  name                              = "OAC-S3"
  description                       = "OAC for static content"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Bucket policy permitindo apenas CloudFront
resource "aws_s3_bucket_policy" "cloudfront" {
  bucket = aws_s3_bucket.site.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "cloudfront.amazonaws.com"
      }
      Action   = "s3:GetObject"
      Resource = "${aws_s3_bucket.site.arn}/*"
      Condition = {
        StringEquals = {
          "AWS:SourceArn" = aws_cloudfront_distribution.cdn.arn
        }
      }
    }]
  })
}
```

## Lambda@Edge

```hcl
resource "aws_cloudfront_function" "redirect" {
  name    = "redirect-www"
  runtime = "cloudfront-js-2.0"
  code    = <<-EOT
function handler(event) {
  var request = event.request;
  var host = request.headers.host.value;
  if (host.startsWith("www.")) {
    var response = {
      statusCode: 301,
      statusDescription: "Moved Permanently",
      headers: {
        location: { value: "https://" + host.substring(4) + request.uri }
      }
    };
    return response;
  }
  return request;
}
EOT
}
```

## WAF + CloudFront

```hcl
resource "aws_wafv2_web_acl" "cloudfront_waf" {
  name        = "waf-cloudfront"
  scope       = "CLOUDFRONT"

  default_action { allow {} }

  rule {
    name     = "AWSManagedRules"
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
      metric_name                = "AWSManagedRules"
      sampled_requests_enabled   = true
    }
  }
}

resource "aws_wafv2_web_acl_association" "cloudfront" {
  resource_arn = aws_cloudfront_distribution.cdn.arn
  web_acl_arn  = aws_wafv2_web_acl.cloudfront_waf.arn
}
```

## Invalidations

```hcl
resource "aws_cloudfront_invalidation" "deploy" {
  distribution_id = aws_cloudfront_distribution.cdn.id
  paths           = ["/*"]
}
```

## Preços

| Recurso | Custo |
|---|---|
| **Data Transfer (US/EU)** | $0.085/GB |
| **Data Transfer (South America)** | $0.109/GB |
| **HTTPS requests** | $0.0100/10k |
| **Invalidation** | $0.005/path (primeiros 1000 grátis) |
| **Lambda@Edge** | Preço Lambda + $0.00005/request |

## Boas Práticas

- **Cache Hit Ratio > 80%**: configure TTLs adequados (1 dia para estático)
- **OAC (Origin Access Control)** em vez de OAI (mais seguro)
- **PriceClass_100** para reduzir custos se não precisar de edge global
- **Compressão automática** habilitada (`compress = true`)
- **HTTP/2** habilitado por padrão (melhor performance)
- **WAF** integrado para proteção contra OWASP Top 10
- **Lambda@Edge** para lógica de borda (redirecionamento, rewrite)
- **Multiple origins** para misturar conteúdo estático e dinâmico
- **Invalidation** apenas quando necessário (cobra por path)
