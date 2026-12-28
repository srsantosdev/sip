<p align="center">
  <img src="docs/banner.jpg" alt="Duas xícaras de café: a da esquerda vazia e apagada, a da direita cheia e iluminada" width="100%">
</p>

<h1 align="center">Sip</h1>

<p align="center">
  Um gole e o seu Mac fica acordado.<br>
  Um clique na barra de menus liga, outro desliga.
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
- **Manter acordado com agentes**: acorda sozinho enquanto um agente de código trabalha.
- **Iniciar com o macOS**

O modo e a duração ficam salvos. A ativação manual sempre começa desligada.

### Agentes

Com **Manter acordado com agentes** ligado, o Sip mantém o Mac acordado enquanto houver uma tarefa em andamento no Claude Code, Codex, Cursor, OpenCode ou Grok Build. Um agente aberto, mas parado, não conta. Quando a última tarefa termina, o Mac volta a dormir normalmente.

- Vale o modo escolhido no menu. A duração só se aplica à ativação manual.
- Um clique com a xícara cheia desliga tudo até uma nova tarefa começar.
- Ao ligar, o Sip acrescenta hooks às configurações globais das ferramentas encontradas. Ao desligar, remove só os dele. Antes de alterar um arquivo existente, cria um backup `.sip-backup-*` ao lado.
- Reinicie as sessões que já estavam abertas. No Codex, aprove os hooks em `/hooks`.
- Desligue a opção antes de apagar o app, para remover os hooks.

O suporte ao Cursor e ao Grok Build ainda é experimental.

Outra ferramenta pode usar o mesmo mecanismo, desde que rode um comando no início e no fim da tarefa:

```bash
echo '{"session_id":"minha-tarefa"}' | ~/.sip/sip-hook start
echo '{"session_id":"minha-tarefa"}' | ~/.sip/sip-hook stop
```

## Instalação

Você precisa do macOS 13 ou superior e das Command Line Tools (`xcode-select --install`). Não precisa do Xcode.

```bash
git clone https://github.com/srsantosdev/sip.git
cd sip
./build.sh
cp -R .build/Sip.app /Applications/
open /Applications/Sip.app
```

Ative "Iniciar com o macOS" só depois de copiar o app para `/Applications`.

> **Não achou a xícara?** Em Macs com notch, o macOS pode esconder ícones quando a barra está cheia. Feche outros apps da barra ou procure entre os itens ocultos.

## Como funciona

Ao ser ativado, o Sip pede ao macOS para não dormir, usando uma *power assertion* do IOKit. Ao ser desativado, ele a libera. Se o app for encerrado, o macOS a libera sozinho.

| Opção no Sip | Assertion |
|---|---|
| Manter tela ligada | `PreventUserIdleDisplaySleep` |
| Manter apenas o sistema acordado | `PreventUserIdleSystemSleep` |

Não há polling nem processos auxiliares residentes. Os timers disparam uma única vez, no fim de um prazo.

Para os agentes, cada hook roda o `sip-hook`, que leva cerca de 7 ms e cria ou apaga um arquivo em `~/.sip/sessions`. O macOS avisa o Sip quando a pasta muda ou quando o processo do agente termina. Uma tarefa sem nenhum sinal por 2 horas é descartada.

### Consumo

Medido em um Mac com Apple Silicon e macOS 27:

| | |
|---|---|
| Tamanho do app | 732 KB, quase tudo do ícone |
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
├── KeepAwake.swift     power assertion e timer
├── AgentMonitor.swift  acompanha as tarefas dos agentes
└── AgentHooks.swift    liga e desliga os hooks
Sources/SipHook/        executável chamado pelos hooks
Resources/agents.js     edita as configurações das ferramentas
scripts/make-icon.swift gera o AppIcon.icns a partir de docs/icon.jpg
```

Para conferir se a assertion está ativa:

```bash
pmset -g assertions | grep Sip
```

Para testar a expiração sem esperar 30 minutos, encerre o Sip e abra com uma duração em segundos:

```bash
open -n .build/Sip.app --args -duration 5
```
