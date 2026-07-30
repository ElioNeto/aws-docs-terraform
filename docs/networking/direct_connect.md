# AWS Direct Connect

## O que é?
Conexão de **rede dedicada** entre seu data center e a AWS. Mais confiável e consistente que a internet pública.

## Velocidades

| Conexão | Velocidade | Uso |
|---|---|---|
| **1 Gbps** | 1 Gbps full-duplex | Empresas médias |
| **10 Gbps** | 10 Gbps full-duplex | Empresas grandes |
| **100 Gbps** | 100 Gbps | Data centers, grandes volumes |
| **Hosted (via parceiro)** | 50 Mbps - 500 Mbps | Escritórios menores |

## Configuração

```hcl
# Conexão física com o provedor
resource "aws_dx_connection" "main" {
  name      = "conexao-dc-aws"
  bandwidth = "1Gbps"
  location  = "Equinix-SP2"  # Localização do provedor

  tags = { Name = "DX-Principal" }
}

# Virtual Interface (VLAN) privada
resource "aws_dx_private_virtual_interface" "vif" {
  connection_id    = aws_dx_connection.main.id
  name             = "vlan-principal"
  vlan             = 100
  address_family   = "ipv4"
  bgp_asn          = 64512
  amazon_address   = "169.254.10.1/30"
  customer_address = "169.254.10.2/30"

  tags = { Name = "VIF-Principal" }
}

# Virtual Gateway (na VPC)
resource "aws_vpn_gateway" "vgw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "DX-VGW" }
}

# Associação
resource "aws_dx_gateway_association" "assoc" {
  dx_gateway_id         = aws_dx_gateway.main.id
  associated_gateway_id = aws_vpn_gateway.vgw.id
}
```

## Direct Connect Gateway (Multi-Região)

```hcl
resource "aws_dx_gateway" "main" {
  name            = "dx-gateway-global"
  amazon_side_asn = 64512
}
```

> Permite conectar a VPCs em múltiplas regiões com uma única conexão DX.

## Custos

| Conexão | Custo/mês |
|---|---|
| **1 Gbps** | ~$0.30/hora ($216/mês) |
| **10 Gbps** | ~$2.25/hora ($1.620/mês) |
| **Port hours** | Pago por hora |
| **Data transfer** | $0.02-$0.04/GB (mais barato que internet) |
| **Hosted** | Variável (via parceiro) |

## DX vs VPN

| Característica | Direct Connect | VPN Site-to-Site |
|---|---|---|
| **Latência** | Consistente | Variável (internet) |
| **Throughput** | 1-100 Gbps | Limitado pelo VPG |
| **SLA** | 99.99% | Melhor esforço |
| **Setup time** | 1-3 meses | Horas |
| **Custo** | Alto | Baixo |
| **Segurança** | Física | Criptografia IPsec |

## Boas Práticas

- **DX + VPN** juntos (DX como primário, VPN como backup)
- **BGP** com prefixos publicitados corretamente (evite overlapping)
- **VLAN tagging** consistente entre on-premises e AWS
- **Jumbo frames** (MTU 9001) para melhor performance
- **Monitoramento** do estado BGP e do link (CloudWatch + alarmes)
- **Planos de contingência** para falha do provedor DX (usar VPN)
- **Para começar**: comece com VPN e migre para DX gradualmente
