# Prévia de janelas do DellBar — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Exibir um painel flutuante com miniaturas (ou fallback textual quando sem permissão) ao clicar em um aplicativo com duas ou mais janelas abertas na barra, permitindo ativar a janela escolhida.

**Architecture:** Extrair a filtragem, ordenação, deduplicação e resolução de títulos/metadados das janelas para `WindowPreview.swift`, um módulo testável sem subir a UI. A captura via `ScreenCaptureKit` e a ativação via Accessibility (`AXUIElement`) ficam isoladas em adaptadores do mesmo módulo. `Controller` decide entre abertura direta para 0/1 janela ou `WindowPreviewPanel` para 2+ janelas.

**Tech Stack:** Swift 6.3.3, AppKit/Cocoa, CoreGraphics, ScreenCaptureKit, ApplicationServices, build universal `x86_64` + `arm64` via `swiftc`.

**Spec:** `docs/superpowers/specs/2026-12-16-previa-janelas-design.md`

## Global Constraints

- Manter Swift/AppKit puro, sem dependências externas.
- Manter compatibilidade com macOS 26+, Intel e Apple Silicon.
- Não alterar nesta etapa o indicador de app aberto nem adicionar “Encerrar aplicativo”.
- Não alterar catálogo, busca, recentes, fixados, atalho global ou multi-monitor.
- Não exigir Gravação de Tela para o catálogo ou abertura simples continuarem funcionando.
- Usar capturas pontuais; não implementar gravação contínua.
- Manter alterações na branch `melhoria-catalogo`; sem merge ou publicação automática.
- Formatar/revisar, compilar e executar cada teste isoladamente com saída completa e `&& echo QA_OK`.

## Review Focus

- Janelas auxiliares, tooltips e overlays (`layer != 0`, pequenas ou transparentes) devem ser filtrados para não gerar prévias falsas; teste na Task 1.
- Janelas sem título devem receber fallback legível sem quebrar a listagem; teste na Task 1.
- Sem Gravação de Tela, o painel deve abrir com títulos/placeholders e ação para Ajustes; testes nas Tasks 2–3.
- Sem Acessibilidade ou com foco específico impossível, o app deve ser ativado normalmente e o painel fechado; teste na Task 2–3.
- Capturas antigas após clique/fechamento devem ser ignoradas e monitores externos removidos; teste na Task 3.

---

### Task 1: Criar modelo e filtragem testável de janelas

**Files:**
- Create: `WindowPreview.swift`
- Test: `tests/window_preview.swift`

**Interfaces:**
- Produces `struct WindowSnapshot: Equatable { let windowID: CGWindowID; let ownerPID: pid_t; let title: String; let bounds: CGRect; let layer: Int; let isOnScreen: Bool; let alpha: Double }`.
- Produces `enum WindowListFilter` com `static func eligibleWindows(from rawInfo: [[String: Any]], pid: pid_t, fallbackTitle: String) -> [WindowSnapshot]` e `static func displayTitle(for rawTitle: String?, fallbackTitle: String, index: Int, total: Int) -> String`.

- [ ] **Step 1: Escrever teste RED**

Criar `tests/window_preview.swift` com dicionários equivalentes a `CGWindowListCopyWindowInfo`: duas janelas normais do PID 42, uma de outro PID, uma com `layer != 0`, uma minúscula, uma transparente, uma duplicada e uma sem título. Afirmar que apenas as duas janelas normais permanecem, sem duplicata, em ordem original e com título legível.

- [ ] **Step 2: Rodar o RED**

Run: `cp tests/window_preview.swift cache/main.swift && swiftc -O -module-cache-path "$PWD/cache" cache/main.swift WindowPreview.swift -o cache/window-preview-test && rm -f cache/main.swift && ./cache/window-preview-test && echo QA_OK`
Expected: erro porque `WindowPreview.swift` não existe.

- [ ] **Step 3: Implementar modelo e filtro**

Ler número, PID, layer, alpha, on-screen, título e bounds dos dicionários; filtrar `ownerPID == pid`, `layer == 0`, `alpha > 0.01`, largura >= 80 e altura >= 60; deduplicar por `windowID`; preservar a ordem recebida; preencher título vazio com nome do app e numeração quando houver mais de uma janela.

- [ ] **Step 4: Rodar o GREEN**

Run: `cp tests/window_preview.swift cache/main.swift && swiftc -O -module-cache-path "$PWD/cache" cache/main.swift WindowPreview.swift -o cache/window-preview-test && rm -f cache/main.swift && ./cache/window-preview-test && echo QA_OK`
Expected: testes de filtragem passam e terminam em `QA_OK`.

### Task 2: Capturar miniaturas e focar janela com fallback

**Files:**
- Modify: `WindowPreview.swift`
- Modify: `tests/window_preview.swift`

**Interfaces:**
- Produces `enum WindowPreviewPolicy` com `shouldShowPreview(windowCount:)`, `thumbnailSize(for:maxSize:)` e `bestMatchingAXIndex(target:candidates:)`.
- Produces `enum WindowSystemBridge` com `windows(for:)`, `hasScreenCaptureAccess()`, `requestScreenCaptureAccess()`, `captureThumbnails(for:maxSize:completion:)` e `focus(_:app:)`.

- [ ] **Step 1: Escrever testes RED**

Testar que 0/1 janela não mostra prévia, 2/5 mostram; proporção de miniatura permanece dentro de `220x136` e não zera; pareamento AX encontra título/geometria corretos e retorna nil sem candidatos compatíveis.

- [ ] **Step 2: Rodar o RED**

Run: `cp tests/window_preview.swift cache/main.swift && swiftc -O -module-cache-path "$PWD/cache" cache/main.swift WindowPreview.swift -o cache/window-preview-test && rm -f cache/main.swift && ./cache/window-preview-test && echo QA_OK`
Expected: erro porque `WindowPreviewPolicy` não existe.

- [ ] **Step 3: Implementar política e bridge do sistema**

- Usar comparação de título e proximidade de frame no pareamento AX.
- `windows(for:)` usa `CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)` e o filtro da Task 1.
- `captureThumbnails` verifica `CGPreflightScreenCaptureAccess()`; sem acesso chama completion com mapa vazio na main queue; com acesso usa `SCShareableContent.excludingDesktopWindows` e `SCScreenshotManager.captureImage`, convertendo para `NSImage`.
- `focus` ativa `NSRunningApplication`; se `AXIsProcessTrusted()` permitir, localiza janela, desminimiza, marca principal e executa `kAXRaiseAction`; se falhar, mantém o app ativado e retorna `false` sem travar.

- [ ] **Step 4: Rodar o GREEN**

Run: `cp tests/window_preview.swift cache/main.swift && swiftc -O -module-cache-path "$PWD/cache" cache/main.swift WindowPreview.swift -o cache/window-preview-test && rm -f cache/main.swift && ./cache/window-preview-test && echo QA_OK`
Expected: filtragem, política e pareamento passam e terminam em `QA_OK`.

### Task 3: Criar painel e integrar a barra

**Files:**
- Modify: `WindowPreview.swift`
- Modify: `main.swift`
- Modify: `build.sh`

**Interfaces:**
- Produces `WindowPreviewPanel: NSPanel` com `show(app:icon:anchor:windows:)` e `dismiss()`.
- `Controller` abre o painel somente para 2+ janelas e mantém o fluxo atual para 0/1.

- [ ] **Step 1: Incluir `WindowPreview.swift` no build**

Alterar a compilação para incluir `main.swift Shortcut.swift Catalog.swift WindowPreview.swift` nos dois architectures.

- [ ] **Step 2: Implementar o painel**

Usar `NSPanel` não-ativante e o helper `glass` existente. Criar `NSScrollView` com cards horizontais para 2 ou mais janelas, cada card com placeholder/miniatura `220x136`, título truncado e aparência atenuada para janela não visível. Guardar token de sessão para ignorar capturas antigas. Sem captura, mostrar títulos e botão “Permitir miniaturas…” que abre `x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture`. Remover monitores globais no `dismiss()` e fechar com Esc/clique externo.

- [ ] **Step 3: Integrar clique de app**

Em `Controller.launch`, localizar o app em execução e consultar suas janelas. Para 2+ janelas, abrir/alternar o painel ancorado ao ícone; para 0/1, preservar ocultar/ativar atual. Ao clicar no card, fechar painel e chamar `WindowSystemBridge.focus`; se Acessibilidade falhar, ativar o app normalmente. Fechar o painel em mudança de espaço ou perda de contexto, sem tocar no layout da barra.

- [ ] **Step 4: Compilar e testar**

Run: `bash build.sh && echo QA_OK`
Run: `cp tests/window_preview.swift cache/main.swift && swiftc -O -module-cache-path "$PWD/cache" cache/main.swift WindowPreview.swift -o cache/window-preview-test && rm -f cache/main.swift && ./cache/window-preview-test && echo QA_OK`
Run: `cp tests/catalog.swift cache/main.swift && swiftc -O -module-cache-path "$PWD/cache" cache/main.swift Catalog.swift -o cache/catalog-test && rm -f cache/main.swift && ./cache/catalog-test && echo QA_OK`
Run: `swiftc -O -module-cache-path "$PWD/cache" tests/main.swift Shortcut.swift -o cache/test && ./cache/test && echo QA_OK`
Expected: build e três suítes terminam em `QA_OK`.

### Task 4: Validar com duas janelas e revisar

**Files:**
- Verify/Modify only if needed: `WindowPreview.swift`, `main.swift`, `build.sh`, `tests/window_preview.swift`

- [ ] **Step 1: Conferir estilo e diff**

Executar `git diff --check`, revisar estilo manualmente se `swift-format` não estiver disponível e reexecutar as suítes finais.

- [ ] **Step 2: Subir o app do worktree e validar manualmente**

Encerrar somente o DellBar do worktree e iniciar o novo build. Testar app com uma janela, VS Code com duas sessões, fallback sem Gravação de Tela, miniaturas com permissão e seleção de uma janela. Registrar claramente o que depender de observação visual.

- [ ] **Step 3: Solicitar revisão única somente leitura**

Enviar ao `revisor-qualidade` os critérios C1–C4, arquivos, evidências de build/testes e pendências; aguardar parecer antes de seguir para indicador de execução ou menu de encerramento.

## Self-Review

- C1: Tasks 1–3 cobrem filtro, consulta real e painel com múltiplas entradas.
- C2: Tasks 2–3 cobrem captura autorizada e fallback sem captura.
- C3: Tasks 2–3 cobrem pareamento AX, ativação e fallback para app.
- C4: Tasks 2–3 preservam abertura direta e tolerância a permissões.
- Todos os cinco riscos do Review Focus têm teste ou proteção explícita na integração.
