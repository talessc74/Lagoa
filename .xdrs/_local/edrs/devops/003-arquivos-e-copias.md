---
name: _local-edr-policy-003-arquivos-e-copias
description: Define onde fica o código oficial, onde se trabalha, como a cópia do iCloud é atualizada e o que fazer com arquivo que sai de uso. Use antes de editar, copiar, mover ou remover qualquer arquivo do projeto.
apply-to: Pessoas e agentes que alteram arquivos do projeto, no Mac ou na nuvem
valid-from: 2026-12-22
---

# _local-edr-policy-003: Arquivos e cópias

## Context and Problem Statement

O projeto existe no GitHub, no Mac e no iCloud. Abrir a cópia errada já fez uma versão antiga parecer a atual.

Question: Qual cópia vale, onde se trabalha e o que acontece com o que sai de uso?

## Decision Outcome

**GitHub é a fonte oficial, o clone do Mac é o lugar de trabalho e o iCloud é só cópia**

As regras foram escritas pelo dono do projeto e valem para todo trabalho.

### Details

#### 01-github-must-be-the-official-source

Todo trabalho deve terminar em commit e push para o GitHub. Nada deve ficar só em pasta solta.

#### 02-work-must-happen-in-the-git-clone

No Mac, a edição e o commit devem ser feitos no clone do git. Mudança feita fora dele (Swift Playgrounds, Downloads, Mesa) deve ser levada para o clone, com commit e push.

#### 03-icloud-copy-must-never-be-edited-by-hand

A cópia em `Projetos/<nome do app>/Código`, no iCloud Drive, deve ser atualizada só pelo gancho do git no Mac, a cada commit ou `git pull`.

#### 04-cloud-work-must-ask-for-git-pull

Quem trabalha na nuvem não alcança o iCloud: deve fazer commit e push e avisar que falta o `git pull` no Mac.

#### 05-files-must-never-be-deleted

Nada deve ser apagado. O que sai de uso deve ir para uma pasta `_arquivo` no mesmo lugar. Policy que sai de vigor deve ir para `_arquivo/` na raiz do repositório, fora de `.xdrs/`, porque todo documento dentro de `.xdrs/` é considerado ativo.

#### 06-repository-name-must-tell-app-from-site

Repositório com SwiftUI no nome é o app; sem o sufixo, pode ser o site. O repositório Lagoa é exceção: contém o app.

#### 07-delivery-must-report-commit-github-and-icloud

Ao terminar, deve-se informar em uma linha o commit, se foi para o GitHub e se o iCloud já foi atualizado.
