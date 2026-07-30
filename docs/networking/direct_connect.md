# AWS Direct Connect

## O que é?

Direct Connect é uma conexão de rede física e dedicada entre seu data center e a AWS. Diferente da VPN (que trafega pela internet pública), o DX passa por um cross-connect em um local de colocation (Equinix, Digital Realty, etc.) diretamente para o backbone da AWS.

**Resultado:** latência consistente, sem variação de horário, sem perda de pacotes por congestionamento de internet.

## Por que usar DX?

| Cenário | Internet | VPN | DX 1 Gbps | DX 10 Gbps |
|---|---|---|---|---|
| **Latência SP → us-east-1** | ~80ms (variável) | ~80ms + overhead | ~60ms (fixo) | ~60ms |
| **Throughput real** | Limitado pelo ISP | ~1 Gbps max | 1 Gbps garantido | 10 Gbps |
| **SLA** | Nenhum | Best-effort | 99.99% | 99.99% |
| **Custo/mês** | ~$200 (500 Mbps) | ~$50 (VPN) | ~$500 (link + DX) | ~$2.500 |
| **Setup** | Horas | Horas | 1-3 meses | 1-3 meses |

## Como contratar

1. **Escolher um parceiro de colocation** (Equinix, Digital Realty, etc.) que tenha presença da AWS
2. **Solicitar uma letra de autorização (LOA)** no console AWS
3. **Enviar a LOA para o provedor** de colocation
4. **Provedor faz o cross-connect** físico entre seu rack e o router da AWS
5. **Configurar BGP** entre seu router e o AWS router
6. **Criar Virtual Interface (VLAN)** para conectar à sua VPC

## Componentes

### Connection (fibra física)

```hcl
resource "aws_dx_connection" "main" {
  name      = "conexao-dc-aws"
  bandwidth = "1Gbps"        # 50Mbps, 100Mbps, 200Mbps, 300Mbps, 400Mbps, 500Mbps, 1Gbps, 10Gbps
  location  = "Equinix-SP2"  # Código do local de colocation

  tags = { Name = "DX-Principal" }
}
```

**Hosted Connection (via parceiro):** Em vez de contratar direto com a AWS, você pode contratar de um parceiro (Equinix Network Edge, Megaport, Console Connect) para velocidades menores:

```hcl
resource "aws_dx_hosted_connection" "parceiro" {
  bandwidth    = "100Mbps"
  connection_id = "dxcon-xxx"  # ID da conexão do parceiro
  owner_account = "123456789012"  # Conta AWS do parceiro
}
```

### Virtual Gateway (na VPC)

```hcl
resource "aws_vpn_gateway" "vgw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "DX-VGW" }
}
```

### Virtual Interface

```hcl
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
```

### Associação com a VPC

```hcl
resource "aws_dx_gateway" "main" {
  name            = "dx-gateway-global"
  amazon_side_asn = 64512
}

resource "aws_dx_gateway_association" "assoc" {
  dx_gateway_id         = aws_dx_gateway.main.id
  associated_gateway_id = aws_vpn_gateway.vgw.id

  allowed_prefixes = [
    "10.0.0.0/16",      # sua VPC
    "192.168.0.0/16",   # rede local (se houver)
  ]
}
```

## Direct Connect Gateway (Multi-Região)

Com o DX Gateway, uma única conexão DX alcança VPCs em **qualquer região**:

```hcl
resource "aws_dx_gateway" "global" {
  name            = "dx-gateway-global"
  amazon_side_asn = 64512
}
```

```
On-premises → DX → DX Gateway → VPC us-east-1
                               → VPC us-west-2
                               → VPC eu-west-1
```

## DX + VPN (HA)

DX sozinho é ponto único de falha — combine com VPN como backup:

```hcl
# DX primário (via DX Gateway)
resource "aws_vpn_connection" "backup" {
  vpn_gateway_id      = aws_vpn_gateway.vgw.id
  customer_gateway_id = aws_customer_gateway.main.id
  type                = "ipsec.1"
}
```

Configure o BGP no seu router para preferir a rota DX e usar a VPN apenas se o DX cair.

## Custos

| Conexão | Custo/hora | Custo/mês |
|---|---|---|
| 50 Mbps (hosted) | $0.07 | ~$50 |
| 100 Mbps (hosted) | $0.14 | ~$100 |
| 500 Mbps (hosted) | $0.70 | ~$500 |
| 1 Gbps | $0.30/hora | ~$216 |
| 10 Gbps | $2.25/hora | ~$1.620 |
| DX Gateway | $0.02/hora | ~$14 |

**Data transfer:** $0.02-0.08/GB (depende da região). Muito mais barato que internet ($0.09-0.15/GB).

## Troubleshooting

### BGP não estabelece

```bash
# Verificar BGP
aws dirm connivif --virtual-interface-id vif-xxx
```

Causas comuns:
- VLAN ID conflitante (verifique se não está em uso)
- BGP ASN duplicado
- Amazon address e customer address trocados
- Firewall bloqueando porta 179 (BGP)
- MTU mismatch (AWS usa 1500 para DX)

### Perda de pacotes

```bash
# Ping com tamanho grande
ping -M do -s 1462 169.254.10.1  # MTU 1500

# Ping jumbo frame
ping -M do -s 8962 169.254.10.1  # MTU 9001 (suportado em DX)
```

## Boas Práticas

1. **DX + VPN** juntos (DX primário, VPN backup)
2. **BGP** para failover automático (rotas do Azure como backup)
3. **DX Gateway** para VPCs em múltiplas regiões
4. **Jumbo frames** (MTU 9001) para melhor throughput
5. **VLAN tagging** consistente entre on-premises e AWS
6. **Monitoramento** do estado BGP (CloudWatch + alarme)
7. **Budgets**: DX tem custo fixo alto — avalie se o volume de dados justifica
8. **Planos de contingência:** tenha VPN pronta caso o link DX caia
