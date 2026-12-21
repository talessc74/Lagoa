# Lagoa

App da Lagoa, desenvolvido sob a governança **ARGUS + XDRS**.

## Governança

A governança vem do pacote npm [`argus-xdrs-governance`](https://github.com/talessc74/Governan-a-e-xdrs)
e está instalada na raiz do repositório:

- `CLAUDE.md` e `AGENTS.md` — instruções lidas pelo agente antes de qualquer ação
- `.seeds/` — o orquestrador ARGUS (`ARGUS.md`) e as 30 seeds
- `.xdrs/_core/` — padrões do framework XDRS (externo, não editar)
- `.xdrs/_local/` — policies próprias do Lagoa, criadas pela Galera de Governança
- `.filedist.lock` — lista dos arquivos externos, que não devem ser editados aqui

Comandos:

```bash
npm install                    # instala o pacote de governança
npm run governance:install     # (re)escreve os arquivos de governança na raiz
npm run governance:check       # confere se os arquivos gerenciados estão em sincronia
npm run xdrs:lint              # valida as policies XDRS
```

Para atualizar a governança, suba a versão de `argus-xdrs-governance` no `package.json`,
rode `npm install` e depois `npm run governance:install`.

## App (Lagoa Party)

Projeto SwiftUI em `LagoaParty.xcodeproj` (iOS 17+, Xcode 16+, só paisagem).
O plano de construção completo está no blueprint do projeto; hoje o app cobre a
**Etapa 1**: modelos de dados e rede local com chat.

```
LagoaParty/
  App/        LagoaPartyApp.swift, Info.plist (rede local + _lagoagame._tcp)
  Models/     GameModels.swift
  Services/   MultipeerManager.swift
  Views/      LobbyView.swift, Components/ChatSidebarView.swift
LagoaPartyTests/  testes dos pacotes de rede
```

Como testar o chat em 2 aparelhos:

1. Abra `LagoaParty.xcodeproj`, escolha seu time em *Signing & Capabilities* e rode em dois aparelhos reais na mesma rede Wi-Fi.
2. Na primeira vez, aceite o pedido de **Rede Local** em cada aparelho.
3. Em um aparelho toque em **Criar sala**; no outro, **Entrar em sala** e escolha a sala.
4. Troque mensagens (texto ou botões rápidos). Se a mensagem chegou nos dois lados, a rede está pronta.

Testes: `xcodebuild test -scheme LagoaParty -destination 'platform=iOS Simulator,name=iPhone 16'`.
