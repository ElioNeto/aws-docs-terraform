# Amazon EC2 (Elastic Compute Cloud)

## O que é?
O EC2 fornece **servidores virtuais** (instâncias) na nuvem com total controle sobre o sistema operacional, hardware e rede.

## Características
- **Tipos de instância:** General purpose (t3), Compute optimized (c5), Memory optimized (r5), Storage optimized (i3), GPU (p3)
- **Modelos de precificação:** Sob demanda, Reserved, Spot, Savings Plans
- **Elasticidade:** Aumente/reduza manualmente ou via Auto Scaling
- **Segurança:** Security Groups (firewall) e pares de chave SSH

## Casos de Uso
- Hospedagem de aplicações web
- Processamento em lote
- Ambientes de desenvolvimento/teste
- Servidores de banco de dados
- Renderização gráfica (instâncias GPU)

## Exemplo Terraform

```hcl
resource "aws_instance" "app" {
  ami           = "ami-0c55b159cbfafe1f0"
  instance_type = "t3.medium"
  key_name      = "minha-chave"

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  vpc_security_group_ids = ["sg-0123456789abcdef0"]
  subnet_id              = "subnet-0123456789abcdef0"

  user_data = <<-EOF
              #!/bin/bash
              yum update -y
              yum install -y httpd
              systemctl start httpd
              EOF

  tags = {
    Name = "WebServer-Producao"
  }
}
```

## Exemplo Spot Instance

```hcl
resource "aws_spot_instance_request" "batch" {
  ami                    = "ami-0c55b159cbfafe1f0"
  instance_type          = "c5.large"
  spot_price            = "0.05"
  spot_type             = "one-time"
  wait_for_fulfillment  = true

  tags = {
    Name = "Processamento-Batch-Spot"
  }
}
```
