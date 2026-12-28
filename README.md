<p align="center">
  <img src="docs/banner.jpg" alt="Duas xícaras de café: a da esquerda vazia e apagada, a da direita cheia e iluminada" width="100%">
</p>

<h1 align="center">Sip</h1>

<p align="center">
  Mantém o Mac acordado com um clique na barra de menus.<br>
  Como o <code>caffeinate</code>, mas sem o terminal.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-1f2937" alt="macOS 13 ou superior">
  <img src="https://img.shields.io/badge/Swift-AppKit-f05138" alt="Swift e AppKit">
  <img src="https://img.shields.io/badge/depend%C3%AAncias-0-b45309" alt="Zero dependências">
</p>

## Como usar

| Ação | Resultado |
|---|---|
| Clique esquerdo | Ativa ou desativa |
| Clique direito ou Control + clique | Abre as opções |

Xícara vazia: o Mac dorme normalmente. Xícara cheia: o Mac fica acordado.

### Opções

- **Manter tela ligada**: nem a tela nem o sistema dormem por inatividade.
- **Manter apenas o sistema acordado**: a tela pode apagar, mas o Mac continua trabalhando.
- **Duração**: 30 minutos, 1, 2 ou 4 horas, ou indefinidamente.
- **Iniciar com o macOS**

O modo e a duração ficam salvos. O app sempre abre desativado.

## Instalação

Você precisa do macOS 13 ou superior e das Command Line Tools (`xcode-select --install`). Não precisa do Xcode.

```bash
git clone https://github.com/srsantosdev/sip.git
cd sip
./build.sh
cp -R build/Sip.app /Applications/
open /Applications/Sip.app
```

Ative "Iniciar com o macOS" só depois de copiar o app para `/Applications`.

> **Não achou a xícara?** Em Macs com notch, o macOS pode esconder ícones quando a barra está cheia. Feche outros apps da barra ou procure entre os itens ocultos.

## Como funciona

O Sip cria uma *power assertion* do IOKit, o mesmo mecanismo usado pelo `caffeinate`, e a libera quando você desativa. Se o app for encerrado, o macOS a libera sozinho.

| Opção no Sip | Assertion | Equivalente |
|---|---|---|
| Manter tela ligada | `PreventUserIdleDisplaySleep` | `caffeinate -d` |
| Manter apenas o sistema acordado | `PreventUserIdleSystemSleep` | `caffeinate -i` |

Não há polling nem processos auxiliares. O único timer dispara uma vez, no fim da duração escolhida.

### Consumo

Medido em um Mac com Apple Silicon e macOS 27:

| | |
|---|---|
| Tamanho do app | 88 KB |
| Memória | cerca de 16 MB |
| CPU em repouso | nenhum tempo de CPU acumulado em 10 s |

Quase toda a memória vem do próprio AppKit: um app vazio com um item na barra de menus já usa cerca de 12 MB.

### Limitação

O Sip impede apenas a suspensão por inatividade. Fechar a tampa ou escolher Repousar no menu Apple ainda pode suspender o Mac.

## Desenvolvimento

```text
Sources/Sip/
├── main.swift          inicia o app sem ícone no Dock
├── AppDelegate.swift   barra de menus, cliques e preferências
└── KeepAwake.swift     power assertion e timer
```

Para conferir se a assertion está ativa:

```bash
pmset -g assertions | grep Sip
```

Para testar a expiração sem esperar 30 minutos, encerre o Sip e abra com uma duração em segundos:

```bash
open -n build/Sip.app --args -duration 5
```
