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
