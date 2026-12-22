#!/bin/sh
# Grava os 4 primeiros caracteres do commit atual em um arquivo de texto.
# Uso: gravar-commit.sh <pasta do projeto> <arquivo de saída>
#
# Roda a cada build (fase "Gravar commit" do alvo LagoaParty). Nunca derruba o
# build por falta de git: sem repositório, grava "----".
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
fi

mkdir -p "$(dirname "$saida")"
printf '%s\n' "$versao" > "$saida"
echo "Versão do app: $versao"
