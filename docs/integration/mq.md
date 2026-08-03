# Amazon MQ

## O que é?
Serviço gerenciado de **message brokers** compatível com Apache ActiveMQ e RabbitMQ.

## Características
- **ActiveMQ:** JMS, NMS, AMQP, STOMP, MQTT, WebSocket
- **RabbitMQ:** AMQP 0-9-1, MQTT, plugins
- **Multi-AZ:** Alta disponibilidade com failover automático
- **EBS-backed:** Persistência em disco
- **CloudWatch:** Métricas de fila e broker

## Casos de Uso
- Migração de brokers on-premises para nuvem
- Aplicações legadas que usam JMS
- Sistemas que precisam de compatibilidade com protocolos padrão
- Integração entre sistemas empresariais

## Exemplo Terraform

```hcl
resource "aws_mq_broker" "rabbit" {
  broker_name        = "rabbitmq-producao"
  engine_type        = "RabbitMQ"
  engine_version     = "3.11"
  host_instance_type = "mq.t3.micro"
  publicly_accessible = false

  subnet_ids         = var.private_subnet_ids
  security_groups    = [aws_security_group.mq.id]

  user {
    username = "admin"
    password = var.mq_password
  }

  tags = {
    Name = "RabbitMQ-Prod"
  }
}
```

## Best Practices

- **Alta Disponibilidade:** Sempre utilize o modo *Active/Standby* (Multi-AZ) em ambientes de produção para garantir failover automático e resiliência.
- **Segurança:** Mantenha os brokers em subnets privadas e utilize Security Groups estritos para limitar o acesso apenas aos recursos necessários.
- **Persistência:** Configure o armazenamento (EBS) de forma adequada à carga esperada.
- **Monitoramento:** Configure alarmes para *CPU Utilization*, *Memory Utilization* e *Disk Usage* do broker, além de métricas de fila específicas.

## Troubleshooting

- **Problemas de conexão:**
  - Verifique os Security Groups e NACLs. O broker deve estar acessível na VPC.
  - Certifique-se de que o certificado TLS/SSL é confiado pelo cliente, caso esteja utilizando conexões seguras.
- **Broker indisponível:**
  - Verifique o *Maintenance Window* no console AWS. Atualizações do sistema podem causar breves indisponibilidades.
- **Consumo alto de memória/disco:**
  - Revise a configuração de retenção de mensagens. Mensagens antigas não consumidas podem esgotar os recursos do broker.

