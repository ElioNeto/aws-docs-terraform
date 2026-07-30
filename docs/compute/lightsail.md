# Amazon Lightsail

## O que é?
Serviço simplificado da AWS para quem precisa de **VPS (Virtual Private Server)** com preço fixo mensal. Ideal para iniciantes e projetos pequenos.

## Características
- **Preço previsível:** Planos fixos a partir de US$ 3,50/mês
- **Recursos inclusos:** VCPU, RAM, SSD, transferência de dados
- **Snapshots:** Backup automático
- **Integração:** Lightsail Load Balancer, CDN, Banco de Dados

## Casos de Uso
- Sites pessoais e portfolios
- Pequenos blogs e landing pages
- Aplicações simples em WordPress, Joomla
- Ambientes de desenvolvimento

## Exemplo Terraform

```hcl
resource "aws_lightsail_instance" "wordpress" {
  name              = "meu-site"
  availability_zone = "us-east-1a"
  blueprint_id      = "wordpress"
  bundle_id         = "micro_2_0"
  key_pair_name     = "minha-chave"

  tags = {
    Environment = "Producao"
  }
}
```
