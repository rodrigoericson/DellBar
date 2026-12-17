# Prévia de janelas do DellBar

## Intenção

Quando um aplicativo tiver duas ou mais janelas abertas, o DellBar deve permitir escolher a janela específica em vez de apenas ativar o aplicativo. A prévia deve ajudar quem trabalha com várias sessões do VS Code e continuar útil mesmo quando o macOS não permitir captura de tela.

## Escopo

- Listar as janelas visíveis/gerenciáveis associadas ao aplicativo clicado.
- Mostrar um painel flutuante com título, ícone e miniatura quando a captura estiver autorizada.
- Permitir clicar em uma janela para tentar ativá-la especificamente.
- Manter o comportamento atual para aplicativos com uma única janela.
- Oferecer fallback textual com títulos quando a captura estiver indisponível, sem bloquear a barra.
- Pedir Gravação de Tela somente quando necessário e oferecer acesso aos Ajustes do Sistema.

## Fora do escopo

- Não alterar nesta etapa o indicador de aplicativo aberto.
- Não adicionar ainda “Encerrar aplicativo” ao menu contextual.
- Não alterar o catálogo, busca, recentes, fixados, atalho global ou multi-monitor.
- Não exigir captura de tela para o catálogo continuar funcionando.
- Não implementar gravação contínua; as imagens serão capturas pontuais/temporárias.

## Abordagem aprovada

Usar APIs nativas do macOS já disponíveis no SDK local: `CGWindowListCopyWindowInfo` para descobrir janelas, `CGWindowListCreateImage`/ScreenCaptureKit conforme a API compatível para capturas e `NSRunningApplication`/identificador de janela para ativação. A implementação deve separar um módulo testável de descoberta e ranqueamento de janelas da camada visual do painel.

O fluxo será híbrido:

1. Sem janelas elegíveis ou com uma única janela: manter abertura direta atual.
2. Com múltiplas janelas: exibir painel flutuante com uma entrada por janela.
3. Com permissão de captura: exibir miniaturas temporárias.
4. Sem permissão: exibir títulos e placeholder, além de ação para abrir Privacidade e Segurança → Gravação de Tela.
5. Ao selecionar: ativar o aplicativo e tentar focar a janela selecionada; se o foco específico não for permitido pelo macOS, ativar ao menos o aplicativo sem quebrar o fluxo.

## Critérios de aceite

1. C1 — Duas ou mais janelas do VS Code aparecem como entradas separadas no painel.
2. C2 — Miniaturas são exibidas quando a permissão de captura está disponível; sem ela, o fallback textual continua utilizável.
3. C3 — Clicar numa entrada tenta selecionar aquela janela específica e fecha o painel.
4. C4 — Um aplicativo com uma única janela continua sendo aberto diretamente; falhas de permissão não derrubam o DellBar.

## Validação

- Testes unitários para filtragem, deduplicação, ordenação e identificação das janelas.
- Build universal para `x86_64` e `arm64`.
- Teste manual com duas janelas do VS Code.
- Validação visual do painel e do fallback sem captura.
