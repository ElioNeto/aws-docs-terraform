# AWS VPN (Virtual Private Network)

## O que é?
Conexão **criptografada** entre sua rede on-premises e a AWS via internet.

## Características
- **Site-to-Site VPN:** Conecta data center à VPC via IPsec
- **Client VPN:** Acesso remoto de usuários individuais
- **Alta disponibilidade:** Dois túneis por conexão
- **Acelerador:** AWS Global Accelerator para otimização
- **Custo:** Baixo custo comparado a Direct Connect

## Casos de Uso
- Conexão segura entre data center e nuvem
- Acesso remoto de funcionários
- Ambientes de desenvolvimento e teste
- Extensão temporária enquanto Direct Connect é provisionado

## Exemplo Terraform

```hcl
resource "aws_vpn_gateway" "vgw" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "VPN-Gateway" }
}

resource "aws_customer_gateway" "cgw" {
  bgp_asn    = 65000
  ip_address = "200.200.200.100"
  type       = "ipsec.1"
  tags = { Name = "Customer-Gateway-DC" }
}

resource "aws_vpn_connection" "vpn" {
  vpn_gateway_id      = aws_vpn_gateway.vgw.id
  customer_gateway_id = aws_customer_gateway.cgw.id
  type                = "ipsec.1"
  static_routes_only  = true

  tags = { Name = "VPN-OnPremises" }
}
```
