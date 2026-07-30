# AWS Application Migration Service (MGN)

## O que é?
Serviço que **migra servidores físicos e virtuais** (VMware, Hyper-V) para AWS com replicação contínua.

## Características
- **Replicação contínua:** Dados sincronizados em tempo real
- **Non-disruptive:** Sem impacto no servidor de origem
- **Test launches:** Teste da migração sem parar a replicação
- **Cutover:** Tempo de parada mínimo (minutos)
- **OS support:** Windows e Linux

## Casos de Uso
- Migração de data centers para AWS (large-scale)
- VMware to AWS Cloud
- Homogeneous migration (mesmo SO)
- DR com replicação contínua

## Exemplo Terraform

```hcl
resource "aws_mgn_source_server" "source" {
  source_server_id = "s-0123456789abcdef0"
}

resource "aws_mgn_replication_configuration_template" "config" {
  replication_configuration_template_id = aws_mgn_source_server.source.source_server_id
  staging_area_subnet_id  = "subnet-01234567"
  staging_area_tags = {
    Name = "MGN-Staging"
  }
}
```
