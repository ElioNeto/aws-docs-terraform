# AWS Snow Family

## O que é?
Dispositivos físicos para transporte de dados em grande escala para a nuvem quando a rede é muito lenta ou cara.

## Dispositivos
- **Snowcone:** 8 TB, portátil (2kg), ideal para borda
- **Snowball Edge:** 80 TB, compute opcional (EC2, Lambda)
- **Snowmobile:** Container de 45 pés, até 100 PB

## Casos de Uso
- Migração de grandes volumes (petabytes)
- Locais remotos sem conectividade
- Coleta de dados em borda (IoT)
- Disaster Recovery com dados massivos

## Exemplo Terraform

```hcl
resource "aws_snowball_edge_device" "meu_snowball" {
  device_type = "EDGE"
  shipping_address = {
    address_line1 = "Rua Principal, 123"
    city          = "Sao Paulo"
    state_or_region = "SP"
    postal_code   = "01234-567"
    country_code  = "BRA"
  }
  device_configuration {
    snowball_edge_device_configuration {
      storage_limit  = 80
      service_role  = aws_iam_role.snowball.arn
    }
  }
}
```
