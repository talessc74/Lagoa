# Jogar online (Game Center)

O caminho para jogar pela internet está pronto no código e **desligado**. Hoje o app joga
só na mesma rede Wi-Fi. A parte online ainda **não foi testada entre aparelhos**: isso
depende da conta paga de desenvolvedor da Apple.

## Limites

- Até 5 jogadores, como na rede local. É uma escolha do jogo, não da Apple.
- Só iPhone e iPad, cada jogador com a sua conta do Game Center.
- Só entra quem foi convidado. Não há sorteio com desconhecidos.
- Ninguém entra depois que a sala abriu, e se o anfitrião sair a sala fecha.
- Não há servidor nosso nem custo por partida.

## O que fazer quando tiver a conta

1. **Assine** o [Apple Developer Program](https://developer.apple.com/programs/) e espere a aprovação.
2. **No Xcode**, abra o alvo LagoaParty, aba *Signing & Capabilities*:
   - escolha o time da conta paga;
   - toque em *+ Capability* e adicione **Game Center**. O Xcode cria o arquivo de
     permissões; faça commit dele.
3. **No App Store Connect**, crie o app (*Apps*, botão +) com o Bundle ID
   `com.lagoaparty.LagoaParty`. Se esse nome já estiver em uso por outra pessoa, troque-o
   no Xcode e use o mesmo aqui.
4. Na página da versão do app, marque a caixa **Game Center**
   ([ajuda da Apple](https://developer.apple.com/help/app-store-connect/configure-game-center/enable-an-app-version-for-game-center/)).
   Não precisa criar placar nem conquista.
5. **Ligue a chave**: em `LagoaParty/Services/FeatureFlags.swift`, troque `onlinePlay` para
   `true`. O teste `jogoOnlineComecaDesligado` passa a falhar de propósito; troque-o junto.
6. **Teste com dois aparelhos** e duas contas do Game Center diferentes, amigas entre si.
   Um deles deve usar a internet do celular, para não ser só a rede de casa.

## O que conferir no primeiro teste

- Tocar em **Jogar online**, convidar, e o outro aceitar com o app fechado e com o app aberto.
- Aceitar um convite no meio de um treino: o treino fecha e a sala abre.
- Quem convidou aparece como **Anfitrião** nos dois aparelhos.
- Uma partida de Disputa inteira. É o jogo que mais usa a internet.
  Se engasgar, o primeiro ajuste é `maxUnreliableBytes` em `GameCenterTransport.swift`.
- Desligar a internet do anfitrião: o outro aparelho volta e mostra o motivo.
- Conta de criança: em *Ajustes > Tempo de Uso*, o jogo com outras pessoas e as mensagens podem
  estar bloqueados. O app respeita: não abre a sala, ou esconde a conversa.

## Como funciona

```
jogos (motores) → MatchController → MultipeerManager (a sala) → RoomTransport
                                                                 ├ MultipeerTransport   rede local
                                                                 └ GameCenterTransport  internet
```

- Os jogos e as regras da sala não sabem qual caminho está em uso.
- No Game Center ninguém é dono da partida. `OnlineSession` escolhe o anfitrião: quem
  convidou. Essa parte não depende da Apple e é testada em `OnlinePlayTests`.
- As fotos do jogo vão comprimidas pela internet (uma de 3,6 KB fica com cerca de 1,1 KB).
