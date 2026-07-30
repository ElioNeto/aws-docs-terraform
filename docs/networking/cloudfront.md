# Amazon CloudFront

## O que é?
**CDN (Content Delivery Network)** global que distribui conteúdo com baixa latência e alta velocidade de transferência.

## Características
- **Edge Locations:** 600+ pontos globalmente
- **Origins:** S3, ALB, EC2, HTTP customizado
- **Lambda@Edge:** Executa código em edge locations
- **Security:** AWS Shield Standard (gratuito), WAF integrado
- **SSL/TLS:** Certificados customizados ou gerenciados
- **Geo-restrição:** Bloqueie por país

## Casos de Uso
- Distribuição de conteúdo estático (imagens, vídeos, CSS/JS)
- APIs com baixa latência global
- Live streaming (HLS, DASH)
- Segurança DDoS (Shield + WAF)
- Aceleração de sites dinâmicos

## Exemplo Terraform

```hcl
resource "aws_cloudfront_distribution" "cdn" {
  origin {
    domain_name = aws_s3_bucket.site.bucket_regional_domain_name
    origin_id   = "S3-Site-Estatico"
    origin_access_control_id = aws_cloudfront_origin_access_control.oac.id
  }

  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"
  price_class         = "PriceClass_100"

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-Site-Estatico"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 3600
    max_ttl                = 86400
    compress               = true
  }

  custom_error_response {
    error_code         = 404
    response_code      = 404
    response_page_path = "/404.html"
  }

  restrictions {
    geo_restriction {
      restriction_type = "blacklist"
      locations        = ["XX"]
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = {
    Name = "CDN-Site-Estatico"
  }
}

resource "aws_cloudfront_origin_access_control" "oac" {
  name                              = "OAC-S3"
  description                       = "OAC for S3 bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}
```
