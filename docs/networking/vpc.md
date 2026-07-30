# Amazon VPC (Virtual Private Cloud)

## O que é?
Rede virtual logicamente isolada dentro da AWS. Você controla endereçamento IP, sub-redes, tabelas de roteamento, gateways e firewalls.

## Arquitetura Completa

```mermaid
graph TB
    subgraph "VPC 10.0.0.0/16"
        subgraph "AZ us-east-1a"
            PUB_A["Public Subnet A<br/>10.0.1.0/24"]
            PRIV_A["Private Subnet A<br/>10.0.10.0/24"]
        end
        subgraph "AZ us-east-1b"
            PUB_B["Public Subnet B<br/>10.0.2.0/24"]
            PRIV_B["Private Subnet B<br/>10.0.11.0/24"]
        end
        IGW["Internet Gateway"]
        NAT["NAT Gateway"]
    end

    IGW --> PUB_A
    IGW --> PUB_B
    PRIV_A --> NAT
    PRIV_B --> NAT
    NAT --> IGW
```

## Componentes Essenciais

```hcl
# VPC
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "VPC-Principal" }
}

# Subnets públicas (3 AZs)
resource "aws_subnet" "public" {
  count                   = 3
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(aws_vpc.main.cidr_block, 4, count.index)
  availability_zone       = var.azs[count.index]
  map_public_ip_on_launch = true

  tags = { Name = "public-${count.index + 1}" }
}

# Subnets privadas (3 AZs)
resource "aws_subnet" "private" {
  count             = 3
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(aws_vpc.main.cidr_block, 4, count.index + 10)
  availability_zone = var.azs[count.index]

  tags = { Name = "private-${count.index + 1}" }
}

# Internet Gateway
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "IGW" }
}

# NAT Gateway (1 por AZ para alta disponibilidade)
resource "aws_eip" "nat" {
  count = 3
  domain = "vpc"
  tags = { Name = "nat-eip-${count.index + 1}" }
}

resource "aws_nat_gateway" "nat" {
  count         = 3
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  tags          = { Name = "nat-${count.index + 1}" }
}

# Route Tables
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = { Name = "rt-public" }
}

resource "aws_route_table" "private" {
  count  = 3
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat[count.index].id
  }

  tags = { Name = "rt-private-${count.index + 1}" }
}

# Associações
resource "aws_route_table_association" "public" {
  count          = 3
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  count          = 3
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}
```

## VPC Endpoints (PrivateLink)

Evita que tráfego para serviços AWS passe pela internet. Essencial para compliance e segurança.

```hcl
# Gateway Endpoints (S3, DynamoDB — gratuitos)
resource "aws_vpc_endpoint" "s3" {
  vpc_id       = aws_vpc.main.id
  service_name = "com.amazonaws.us-east-1.s3"
  route_table_ids = aws_route_table.private[*].id

  tags = { Name = "vpce-s3" }
}

# Interface Endpoints (demais serviços — pagos)
resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.us-east-1.ecr.api"
  vpc_endpoint_type = "Interface"
  subnet_ids        = aws_subnet.private[*].id
  security_group_ids = [aws_security_group.vpce.id]
  private_dns_enabled = true
}

resource "aws_vpc_endpoint" "logs" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.us-east-1.logs"
  vpc_endpoint_type = "Interface"
  subnet_ids        = aws_subnet.private[*].id
  security_group_ids = [aws_security_group.vpce.id]
  private_dns_enabled = true
}
```

## Flow Logs (Auditoria de Tráfego)

```hcl
resource "aws_flow_log" "main" {
  log_destination      = aws_s3_bucket.flow_logs.arn
  log_destination_type = "s3"
  traffic_type         = "ALL"
  vpc_id               = aws_vpc.main.id

  destination_options {
    file_format = "parquet"
    per_hour_partition = true
  }

  tags = { Name = "vpc-flow-logs" }
}
```

## VPC Peering

```hcl
resource "aws_vpc_peering_connection" "peer" {
  vpc_id      = aws_vpc.main.id
  peer_vpc_id = aws_vpc.outro.id
  auto_accept = true

  tags = { Name = "peering-main-other" }
}

# Rotas para o peering
resource "aws_route" "peer_main_to_other" {
  route_table_id         = aws_route_table.private[0].id
  destination_cidr_block = aws_vpc.outro.cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection.peer.id
}
```

## Transit Gateway (Hub Central)

Para conectar múltiplas VPCs e on-premises de forma centralizada.

```hcl
resource "aws_ec2_transit_gateway" "tgw" {
  description = "Transit Gateway Central"
  default_route_table_association = "enable"
  default_route_table_propagation = "enable"

  tags = { Name = "TGW-Central" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "attach" {
  subnet_ids         = aws_subnet.private[*].id
  transit_gateway_id = aws_ec2_transit_gateway.tgw.id
  vpc_id             = aws_vpc.main.id
}
```

## Boas Práticas

- **Use pelo menos 3 AZs** para alta disponibilidade
- **Subnets públicas** apenas para ALB, NAT Gateway, bastion
- **Subnets privadas** para workloads, banco de dados, workers
- **NAT Gateway** por AZ para evitar ponto único de falha
- **VPC Endpoints** para S3 e DynamoDB (gratuitos, evitam NAT)
- **Flow Logs** habilitados para auditoria e troubleshooting
- **Tags** consistentes em todos os recursos de rede
- **CIDR blocks** com sobreposição zero entre VPCs (planejamento)
- **Não use VPC Peering** em escala — prefira Transit Gateway
