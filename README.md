# DellBar

**Uma barra de tarefas de ponta a ponta para o macOS Tahoe.** Abra um app, volte ao que estava fazendo ou encontre um disco conectado sem tirar as mãos do teclado por muito tempo.

[**Baixar a DellBar 1.4.1 para Mac**](https://github.com/rodrigoericson/DellBar/releases/download/v1.4.1/DellBar-1.4.1.zip) · [Versões](https://github.com/rodrigoericson/DellBar/releases) · [Sugerir uma melhoria](https://github.com/rodrigoericson/DellBar/issues/new)

![Ilustração da DellBar com a barra inferior e o menu em duas colunas](docs/dellbar.svg)

**macOS 26+** · Intel e Apple Silicon · Swift e AppKit · Interface em português brasileiro

## Experimente em 30 segundos

Clique nos **nove quadradinhos** no canto inferior esquerdo. Digite `calc` e pressione **Enter**. Com a Calculadora aberta, clique com o botão direito no ícone dela na barra e escolha **Fixar na barra**. Pronto, ela continua ali depois de fechar.

## Tudo à mão

- **Uma barra baixa e contínua.** São 42 pontos de altura, com fundo translúcido, ícones dos apps fixados e abertos, indicadores de execução e destaque para o app ativo. Clique no app ativo para ocultá-lo e de novo para voltar.
- **Um menu em duas colunas.** O efeito Liquid Glass fica mais opaco no menu para facilitar a leitura. Cada coluna tem rolagem própria.
- **À esquerda, atalhos do Finder.** Recentes, Compartilhado, Aplicativos, Mesa, Documentos, Downloads, Imagens, iCloud Drive, pasta pessoal, AirDrop e Lixo. A lista de discos é atualizada sempre que você abre o menu.
- **À direita, seus aplicativos.** A busca já abre com foco. Os cinco apps usados mais recentemente ficam acima da lista alfabética. Ao digitar, a lista dá lugar aos resultados. Ajustes e Mais ficam no rodapé.
- **Mais de uma tela?** Escolha em **Mais** se a barra aparece em todas as telas ou só na principal. O atalho procura a barra da tela onde está o ponteiro.
- **O Dock continua disponível.** Use **⌘ + ⌥ + D** para alternar a ocultação automática do Dock se quiser liberar espaço.

## Instalação

1. [Baixe o ZIP](https://github.com/rodrigoericson/DellBar/releases/latest) e descompacte. Para atualizar, encerre primeiro em **Mais → Sair da DellBar**.
2. Copie **DellBar.app** para Aplicativos e abra. A distribuição tem assinatura local e ainda não é notarizada pela Apple. Se o macOS bloquear a abertura, confira a origem do arquivo e consulte as [orientações da Apple](https://support.apple.com/pt-br/102445).
3. Para abrir junto com o Mac, vá a **Ajustes do Sistema → Geral → Itens de Início de Sessão e Extensões**. Em **Abrir no Início da Sessão**, clique em **+** e escolha DellBar.app.

## Atalhos e controles

| Ação | Como usar |
| --- | --- |
| Abrir ou fechar o menu | Clique na grade ou toque e solte ⌘ sozinho |
| Usar um teclado de PC | Experimente a tecla Windows. Em **Mais**, alterne entre Command e Control se as teclas estiverem trocadas |
| Escolher um app | Digite parte do nome, navegue com ↑ e ↓ e pressione Enter |
| Fechar o menu | Pressione Esc ou clique fora |
| Fixar ou desafixar | Clique com o botão direito no ícone da barra |
| Limpar os apps recentes ou desativar o atalho | Abra **Mais** |

O toque precisa durar menos de 650 ms. Combinações como ⌘C, cliques e rolagens cancelam o gesto. A escolha do modificador vale para todos os teclados.

### Por que a DellBar pede Monitoração de Entrada?

É uma permissão ampla do macOS usada pelo atalho global. O botão da grade funciona sem ela. Para habilitar o atalho, procure **DellBar** em **Ajustes do Sistema → Privacidade e Segurança → Monitoração de Entrada** e reabra o app se solicitado. Se o atalho parar após uma atualização, desative e reative a permissão para a cópia instalada.

O [observador do atalho](Shortcut.swift) é somente leitura. Ele identifica o modificador e cancela o gesto ao detectar outras entradas. A DellBar não grava texto digitado nem envia dados pela rede. As preferências e os caminhos dos apps fixados e recentes ficam no Mac.

## Para quem quer mexer no código

Use as ferramentas de linha de comando do Xcode com o SDK do macOS 26.

```sh
git clone https://github.com/rodrigoericson/DellBar.git
cd DellBar
bash build.sh
swiftc -O -module-cache-path "$PWD/cache" tests/main.swift Shortcut.swift -o cache/test
./cache/test
```

O build gera **DellBar.app** universal. Os testes cobrem a lógica do gesto. Confira permissões, teclado físico e posicionamento nas telas no Mac de destino. A busca percorre diretamente as pastas de aplicativos do sistema e do usuário, incluindo Utilitários. Apps em subpastas personalizadas podem não aparecer.

## Quer ajudar?

[Abra uma issue](https://github.com/rodrigoericson/DellBar/issues/new) com sua ideia ou conte o que aconteceu. Para relatar um problema, inclua a versão do macOS, o tipo de teclado, quantas telas usa e os passos para reproduzir. Oculte dados pessoais nas capturas.
