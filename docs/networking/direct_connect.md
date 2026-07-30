# AWS Direct Connect

## O que é?
Conexão de **rede dedicada** entre seu data center e a AWS. Mais confiável e consistente que a internet pública.

## Características
- **Velocidades:** 50 Mbps a 100 Gbps
- **Latência:** Reduzida e consistente
- **Segurança:** Conexão privada, sem passar pela internet
- **VLANs:** Múltiplas VPCs via uma única conexão
- **Direct Connect Gateway:** Conecta múltiplas regiões

## Casos de Uso
- Cargas de trabalho críticas com requisitos de latência
- Transferência de grandes volumes de dados
- Ambientes híbridos (on-premises + cloud)
- Disaster Recovery com replicação consistente

## Exemplo Terraform

```hcl
resource "aws_dx_connection" "dx" {
  name      = "Conexao-Direct-Connect"
  bandwidth = "1Gbps"
  location  = "Equinix-SP2"

  tags = {
    Name = "DX-Principal"
  }
}

resource "aws_dx_private_virtual_interface" "vif" {
  connection_id    = aws_dx_connection.dx.id
  name             = "VLAN-Principal"
  vlan             = 100
  address_family   = "ipv4"
  bgp_asn          = 64512
  amazon_address   = "169.254.10.1/30"
  customer_address = "169.254.10.2/30"

  tags = {
    Name = "VIF-DX"
  }
}
```
