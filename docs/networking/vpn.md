# AWS VPN

## O que é?

VPN cria um túnel criptografado entre sua rede on-premises e a AWS sobre a internet pública. Dois tipos:

- **Site-to-Site VPN** — conecta um data center/escritório inteiro à AWS
- **Client VPN** — conecta usuários individuais (funcionários remotos) à AWS

## Site-to-Site VPN

### Componentes

- **Customer Gateway (CGW):** representa seu roteador on-premises
- **Virtual Private Gateway (VGW):** gateway da AWS na sua VPC
- **VPN Connection:** túneis IPsec (2 por padrão para HA)

### Configuração

```hcl
# Customer Gateway (seu roteador on-premises)
resource "aws_customer_gateway" "main" {
  bgp_asn    = 65000
  ip_address = "200.200.200.100"  # IP público do seu roteador
  type       = "ipsec.1"

  tags = { Name = "CGW-DataCenter" }
}

# VPN Gateway (lado AWS)
resource "aws_vpn_gateway" "vgw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "VGW-Principal" }
}

# Conexão VPN (cria 2 túneis automáticos)
resource "aws_vpn_connection" "main" {
  vpn_gateway_id      = aws_vpn_gateway.vgw.id
  customer_gateway_id = aws_customer_gateway.main.id
  type                = "ipsec.1"
  static_routes_only  = false  # usa BGP para rotas dinâmicas

  # Configuração opcional dos túneis
  tunnel1_preshared_key = var.tunnel1_key
  tunnel2_preshared_key = var.tunnel2_key
  tunnel1_inside_cidr   = "169.254.10.0/30"
  tunnel2_inside_cidr   = "169.254.11.0/30"

  tags = { Name = "VPN-DataCenter" }
}

# Rotas na VPC para alcançar on-premises
resource "aws_route" "to_on_prem" {
  route_table_id         = aws_route_table.private[0].id
  destination_cidr_block = "192.168.0.0/16"
  gateway_id             = aws_vpn_gateway.vgw.id
}

# Rotas on-premises (via customer gateway)
resource "aws_vpn_connection_route" "on_prem_routes" {
  destination_cidr_block = "10.0.0.0/16"  # CIDR da VPC
  vpn_connection_id      = aws_vpn_connection.main.id
}
```

### Dois Túneis (HA)

A VPN connection cria **dois túneis IPsec** automaticamente. Configure ambos no seu roteador para alta disponibilidade:

| Túnel | Endpoint AWS | Status |
|---|---|---|
| 1 | 52.x.x.x | Active (primário) |
| 2 | 54.x.x.x | Standby (secundário) |

O BGP detecta falha e comuta entre túneis em < 30 segundos.

## Client VPN (Acesso Remoto)

```hcl
resource "aws_ec2_client_vpn_endpoint" "vpn" {
  description       = "VPN para funcionários remotos"
  server_certificate_arn = aws_acm_certificate.server.arn
  client_cidr_block      = "10.100.0.0/16"
  split_tunnel           = true  # só tráfego VPC vai pela VPN

  authentication_options {
    type                       = "certificate-authentication"
    root_certificate_chain_arn = aws_acm_certificate.root.arn
  }

  connection_log_options {
    enabled               = true
    cloudwatch_log_group  = aws_cloudwatch_log_group.vpn.id
    cloudwatch_log_stream = aws_cloudwatch_log_stream.vpn.name
  }

  tags = { Name = "Client-VPN" }
}

# Regra de autorização
resource "aws_ec2_client_vpn_authorization_rule" "access" {
  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.vpn.id
  target_network_cidr    = aws_vpc.main.cidr_block
  authorize_all_groups   = true
}

# Associação com subnet
resource "aws_ec2_client_vpn_network_association" "main" {
  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.vpn.id
  subnet_id              = aws_subnet.private[0].id
}
```

**split_tunnel = true:** Apenas tráfego destinado à VPC passa pela VPN. Tráfego para internet vai direto pelo ISP do usuário. Mais barato (menos dados na VPN) e mais rápido (navegação normal).

## DX + VPN (DR)

| Cenário | RTO | Custo |
|---|---|---|
| Apenas DX | Minutos (se DX falhar, fica fora) | $500-2.000/mês |
| DX + VPN (backup) | ~30s (BGP failover automático) | $50/mês extra |
| Apenas VPN | Imediato | $50/mês |

A configuração para failover automático é no **seu roteador** — anuncie a mesma rota via BGP nos dois túneis, com métrica menor para o DX (preferido) e maior para a VPN (backup).

```bash
# Configuração Cisco IOS (exemplo)
route-map SET_METRICS permit 10
 match ip address prefix-list VPC_ROUTES
 set metric 100     # DX = métrica baixa (preferido)
!
route-map SET_METRICS permit 20
 match ip address prefix-list VPC_ROUTES
 set metric 500     # VPN = métrica alta (backup)
```

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "vpn_tunnel" {
  alarm_name          = "vpn-tunnel-1-down"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "TunnelState"
  namespace           = "AWS/VPN"
  period              = 300
  statistic           = "Average"
  threshold           = 1

  dimensions = {
    VpnId = aws_vpn_connection.main.id
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Boas Práticas

1. **BGP** em vez de rotas estáticas (failover automático)
2. **DX + VPN** para produção (DX primário, VPN backup)
3. **Túneis duplos** (já são criados automaticamente)
4. **Split tunnel** no Client VPN (evita gargalo e custo)
5. **CloudWatch** monitorando estado dos túneis
6. **MTU 1436** (padrão IPsec) — suficiente para tráfego geral
7. **NAT traversal** habilitado no roteador (atravessa firewalls)
8. **Pre-shared keys (PSK)** via Secrets Manager
9. **Client VPN** para acesso remoto (mais seguro que RDP exposto)
