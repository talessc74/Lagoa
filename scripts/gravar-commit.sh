#!/bin/sh
# Grava os 4 primeiros caracteres do commit atual em um arquivo de texto.
# Uso: gravar-commit.sh <pasta do projeto> <arquivo de saída>
#
# Roda a cada build (fase "Gravar commit" do alvo LagoaParty). Nunca derruba o
# build por falta de git: sem repositório, usa o commit que o `git archive` deixou em
# commit-exportado.txt (caso da cópia do iCloud); sem isso também, grava "----".
set -eu

projeto=$1
saida=$2
versao="----"

# Só vale o repositório cuja raiz é a própria pasta do projeto. Uma cópia do código
# dentro de outro repositório não pode mostrar o commit dele.
if prefixo=$(git -C "$projeto" rev-parse --show-prefix 2>/dev/null) && [ -z "$prefixo" ]; then
    if commit=$(git -C "$projeto" rev-parse --verify HEAD 2>/dev/null); then
        versao=$(printf '%.4s' "$commit")
    fi
elif [ -r "$projeto/scripts/commit-exportado.txt" ]; then
    # No clone este arquivo só tem o marcador $Format; o `git archive` põe o hash.
    commit=$(head -n 1 "$projeto/scripts/commit-exportado.txt")
    case $commit in
        *[!0-9a-f]* | "") ;;
        *) versao=$(printf '%.4s' "$commit") ;;
    esac
fi

mkdir -p "$(dirname "$saida")"
printf '%s\n' "$versao" > "$saida"
echo "Versão do app: $versao"
