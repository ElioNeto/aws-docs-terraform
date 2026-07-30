# Amazon Lex

## O que é?
Serviço para **construir chatbots e assistentes de conversação** usando a mesma tecnologia do Alexa.

## Características
- **ASR:** Reconhecimento de fala automático
- **NLU:** Compreensão de linguagem natural
- **Slots:** Coleta de informações do usuário
- **Multi-turn:** Conversas com múltiplas interações
- **Channels:** Integração com Facebook, Slack, Twilio, Web UI
- **Lambda:** Validação e lógica de negócio

## Casos de Uso
- Chatbots de atendimento ao cliente
- Assistentes de autoatendimento
- Agendamento de pedidos e serviços
- FAQ interativo
- Automação de help desk

## Exemplo Terraform

```hcl
resource "aws_lex_bot" "order_bot" {
  name           = "OrderBot"
  description    = "Bot para fazer pedidos"
  voice_id       = "Joanna"
  child_directed = false
  process_behavior = "BUILD"
  locale         = "pt-BR"

  intent {
    intent_name    = "FazerPedido"
    intent_version = "$LATEST"
  }

  clarification_prompt {
    max_attempts = 3
    messages {
      content      = "Desculpe, nao entendi. Pode repetir?"
      content_type = "PlainText"
    }
  }

  abort_statement {
    messages {
      content      = "Desculpe, nao consegui processar seu pedido."
      content_type = "PlainText"
    }
  }
}
```
