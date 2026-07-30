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
