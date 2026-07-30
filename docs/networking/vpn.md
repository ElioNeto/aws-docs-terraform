# AWS VPN

## O que é?
Conexão **criptografada** entre sua rede on-premises e a AWS via internet pública.

## Site-to-Site VPN

```hcl
# Customer Gateway (seu roteador)
resource "aws_customer_gateway" "main" {
  bgp_asn    = 65000
  ip_address = "200.200.200.100"  # IP público do seu roteador
  type       = "ipsec.1"

  tags = { Name = "CGW-DataCenter" }
}

# VPN Gateway (na AWS)
resource "aws_vpn_gateway" "vgw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "VGW-Principal" }
}

# Conexão VPN (2 túneis automáticos)
resource "aws_vpn_connection" "main" {
  vpn_gateway_id      = aws_vpn_gateway.vgw.id
  customer_gateway_id = aws_customer_gateway.main.id
  type                = "ipsec.1"

  # Opções de tunelamento
  tunnel1_preshared_key = var.vpn_pre_shared_key_1
  tunnel2_preshared_key = var.vpn_pre_shared_key_2

  tags = { Name = "VPN-DataCenter" }
}

# Rotas estáticas (se não usar BGP)
resource "aws_vpn_connection_route" "on_prem" {
  destination_cidr_block = "192.168.0.0/16"
  vpn_connection_id      = aws_vpn_connection.main.id
}

# Route na VPC
resource "aws_route" "to_on_prem" {
  route_table_id         = aws_route_table.private[0].id
  destination_cidr_block = "192.168.0.0/16"
  gateway_id             = aws_vpn_gateway.vgw.id
}
```

## Client VPN (Acesso Remoto)

```hcl
resource "aws_ec2_client_vpn_endpoint" "remote" {
  description = "VPN para funcionários remotos"
  server_certificate_arn = aws_acm_certificate.server.arn
  client_cidr_block      = "10.100.0.0/16"

  authentication_options {
    type = "certificate-authentication"
    root_certificate_chain_arn = aws_acm_certificate.root.arn
  }

  connection_log_options {
    enabled               = true
    cloudwatch_log_group  = aws_cloudwatch_log_group.vpn.id
    cloudwatch_log_stream = aws_cloudwatch_log_stream.vpn.name
  }
}

# Regra de autorização (acesso à VPC)
resource "aws_ec2_client_vpn_authorization_rule" "access" {
  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.remote.id
  target_network_cidr    = aws_vpc.main.cidr_block
  authorize_all_groups   = true
}

# Associação com subnet
resource "aws_ec2_client_vpn_network_association" "main" {
  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.remote.id
  subnet_id              = aws_subnet.private[0].id
}
```

## DX vs VPN

| | Direct Connect | VPN |
|---|---|---|
| **Setup** | 1-3 meses | Horas |
| **Custo** | $$ | $ |
| **Throughput** | 1-100 Gbps | ~1.25 Gbps por túnel |
| **Latência** | Consistente | Variável |
| **SLA** | 99.99% | Best-effort |
| **Ideal para** | Produção crítica | Dev/teste, DR backup |

## Boas Práticas

- **Dois túneis** automáticos (AWS cria dois para HA)
- **BGP** em vez de rotas estáticas (failover automático)
- **Pre-shared keys** via Secrets Manager (nunca no código)
- **Monitoramento** do estado dos túneis (CloudWatch + alarmes)
- **VPN como backup** do Direct Connect (DR)
- **NAT traversal** habilitado para atravessar firewalls
- **MTU 1436** (padrão) — suficiente para tráfego geral
- **CloudWatch Logs** para tunnela estado e erros
