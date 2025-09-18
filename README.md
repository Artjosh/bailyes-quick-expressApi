<h1 align="center">Bailyes – WhatsApp bot + REST API (Express)</h1>

<p align="center">
    <br>
  <a href="https://pixabay.com/vectors/run-sport-stand-success-ready-2872201/">
    <img src="https://cdn.pixabay.com/photo/2017/10/20/18/10/run-2872201_960_720.png" width="160px" height="120px"/>
  </a>
  <br><br>
  Bot com Baileys® (WhatsApp Web API) e endpoint REST para envio de mensagens
  <br>
</p>

<br>

## Como rodar com Docker (recomendado)

```sh
docker compose up
```

## Endpoint REST

- Rota: `POST /send`
- Corpo JSON:

```json
{
  "numero": "5511999999999",
  "nome": "Joao",
  "mensagem": "Olá"
}
```

- Comportamento: envia para `numero@s.whatsapp.net` o texto `"nome: mensagem"`.

### Exemplo com curl

```bash
curl -X POST http://localhost:3000/send \
  -H "Content-Type: application/json" \
  -d '{"numero":"5511999999999","nome":"Joao","mensagem":"Teste via API"}'
```



## Uso (DM)

Após escanear o QR Code, envie "ping" em DM para a conta logada. O bot responde "pong". Mensagens em grupos são ignoradas por padrão.

<p align="center">
  <br>
    <img src="https://github.com/Paguiar735/whatsmeow-quickstart/raw/main/bot_in_action.jpg" width="262px" height="120px"/>
  <br><br>
</p>


## Avisos

> **Warning**: WhatsApp's averse to any type of automation that it considers to be "Harm[ful] to WhatsApp or [their] Users" on its platform, unless it's coming from an official WhatsApp Businesses API partner. So, it’s advisable to read WhatsApp's [Terms of Service](https://www.whatsapp.com/legal/terms-of-service) in order not to break them. Use this software at your own risk.

> **Note**: Baseado no quickstart do Baileys®. 

> **Note**: We are not affiliated, associated, authorized, endorsed by or in any way officially connected to WhatsApp, LLC. ([www.whatsapp.com](https://www.whatsapp.com)).

> **Note**: We are not affiliated, associated, authorized, endorsed by or in any way officially connected to Baileys®. ([https://github.com/WhiskeySockets/Baileys](https://github.com/WhiskeySockets/Baileys)).

> **Note**:
> Copyright Disclaimer under section 107 of the Copyright Act 1976, allowance is made for “fair use” for purposes such as criticism, comment, news reporting, teaching, scholarship, education and research.
> Fair use is a use permitted by copyright statute that might otherwise be infringing.
> Non-profit, educational or personal use tips the balance in favor of fair use.
