# AWS Snow Family

## O que é?
Dispositivos físicos para transporte de dados em grande escala para a nuvem, quando a rede é muito lenta ou os dados são volumosos demais.

## Dispositivos

| Dispositivo | Storage | Compute | Ideal para |
|---|---|---|---|
| **Snowcone** | 8 TB HDD + 4 TB SSD | 2 vCPU, 4 GB RAM | Borda, IoT, portátil (~2kg) |
| **Snowball Edge Compute** | 42 TB | 52 vCPU + GPU | Processamento na borda |
| **Snowball Edge Storage** | 80 TB | 40 vCPU | Migração de dados |
| **Snowmobile** | Até 100 PB | Não | Container de 45 pés |

## Snowball Edge Storage

```hcl
resource "aws_snowball_edge_device" "migration" {
  device_type           = "STORAGE_ONLY"
  shipping_address {
    address_line1  = "Rua Principal, 123"
    city           = "Sao Paulo"
    state_or_region = "SP"
    postal_code    = "01234-567"
    country_code   = "BRA"
  }

  device_configuration {
    snowball_edge_device_configuration {
      storage_limit     = 80  # TB
      service_role      = aws_iam_role.snowball.arn
      snowball_device_type = "EDGE_STORAGE"
    }
  }

  description = "Migração de dados do datacenter"
}
```

## Quando Usar

| Cenário | Tempo via Internet | Tempo via Snowball |
|---|---|---|
| **10 TB** (100 Mbps) | ~12 dias | 1-2 dias (com shipping) |
| **100 TB** (100 Mbps) | ~4 meses | 1-2 semanas |
| **1 PB** (1 Gbps) | ~3 meses | 2-3 semanas |
| **100 PB** | ~25 anos | Snowmobile 2-3 meses |

## Preços

| Dispositivo | Custo | **Inclui** |
|---|---|---|
| **Snowcone** | $200/job | 10 dias de uso |
| **Snowball Edge** | $300/job | 10 dias de uso |
| **Snowmobile** | $0.005/GB | 1 mês de uso |
| **Shipping** | Grátis (BR) | - |
| **Data transfer** | Grátis (importação) | - |

Custo adicional se exceder o período incluso (~$40-100/dia extra)

## Boas Práticas

- **Criptografia**: dados são criptografados em repouso (KMS)
- **Tracking**: número de tracking visível no console AWS
- **Clusters**: múltiplos Snowballs para > 80 TB
- **Edge Computing**: Snowcone + Lambda para processamento na borda
- **Snowball Client**: ferramenta para gerenciar transferência local
- **Planejamento**: considere 1-2 semanas para o ciclo completo de cada job
