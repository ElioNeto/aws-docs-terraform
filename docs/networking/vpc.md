# Amazon VPC (Virtual Private Cloud)

## O que é?
Rede virtual logicamente isolada dentro da AWS. Você controla IPs, sub-redes, rotas e gateways.

## Características
- **Subnets:** Públicas e privadas
- **Route Tables:** Tabelas de roteamento
- **Internet Gateway:** Acesso à internet
- **NAT Gateway:** Instâncias privadas acessam internet
- **VPC Peering:** Conexão entre VPCs
- **Transit Gateway:** Hub central para múltiplas VPCs/on-premises
- **Endpoints:** Acesso privado a serviços AWS (S3, DynamoDB)
- **Flow Logs:** Logs de tráfego para auditoria

## Casos de Uso
- Isolamento de ambientes (dev, staging, prod)
- Aplicações multi-camadas (web, app, db)
- Conexão híbrida com data centers
- Microservices com comunicação privada

## Exemplo Terraform

```hcl
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "VPC-Principal"
  }
}

resource "aws_subnet" "public" {
  count                   = 3
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.${count.index}.0/24"
  availability_zone       = element(var.azs, count.index)
  map_public_ip_on_launch = true

  tags = {
    Name = "Subnet-Publica-${count.index + 1}"
  }
}

resource "aws_subnet" "private" {
  count             = 3
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.${count.index + 10}.0/24"
  availability_zone = element(var.azs, count.index)

  tags = {
    Name = "Subnet-Privada-${count.index + 1}"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "IGW-Principal" }
}

resource "aws_eip" "nat" {
  domain = "vpc"
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id
  tags = { Name = "NAT-Gateway" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = { Name = "RT-Publica" }
}

resource "aws_route_table_association" "public" {
  count          = 3
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }
  tags = { Name = "RT-Privada" }
}

resource "aws_route_table_association" "private" {
  count          = 3
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id       = aws_vpc.main.id
  service_name = "com.amazonaws.us-east-1.s3"

  tags = { Name = "Endpoint-S3" }
}
```
