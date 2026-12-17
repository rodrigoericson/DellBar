# Melhoria do catálogo de aplicativos — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fazer o DellBar encontrar aplicativos em subpastas relevantes, reutilizar o catálogo em memória e ordenar a busca por relevância, sem alterar o visual ou os comportamentos já existentes.

**Architecture:** Extrair a descoberta, o cache e o ranqueamento para `Catalog.swift`, um módulo pequeno e testável que não inicializa a UI. `Controller` manterá uma instância de `AppCatalog` e a invalidará quando houver sinais de mudança de apps; `Launcher` consumirá as entradas já deduplicadas e ranqueadas, preservando recentes, fixos e abertura.

**Tech Stack:** Swift 6.3.3, Foundation/AppKit, `FileManager`, executável de testes com `precondition`, build universal (`x86_64` + `arm64`) via `swiftc`.

**Spec:** `docs/retomada-melhoria-catalogo.md`

## Global Constraints

- Manter Swift/AppKit puro, sem dependências externas.
- Manter compatibilidade com macOS 26+, Intel e Apple Silicon.
- Não alterar visual da barra/menu, animações ou comportamento de múltiplos monitores.
- Não alterar atalho global, permissões, assinatura/notarização ou publicação.
- Excluir `DellBar.app` do catálogo e preservar `Finder.app`, abrir, fixar e recentes.
- Trabalhar somente na branch `melhoria-catalogo`; sem merge automático.
- O agente principal formata, compila e executa cada teste isoladamente com saída integral e `&& echo QA_OK`.

## Review Focus

- Raiz inexistente ou sem permissão: a descoberta deve ignorar a raiz inválida e retornar os demais resultados sem quebrar o menu; teste na Task 1.
- Pacote `.app` em subpasta e bundles internos: deve descobrir `.app` até profundidade 3, mas nunca enumerar o conteúdo interno de um `.app`; teste na Task 1.
- Duplicatas entre raízes, symlinks ou recentes: deve manter uma única entrada por caminho resolvido e por `bundleIdentifier`; testes nas Tasks 1 e 3.
- Consulta vazia, espaços, maiúsculas/acentos e correspondência no meio vs. palavra vs. prefixo: deve priorizar prefixo > início de palavra > meio e preservar nome do pacote sem `.app` na busca; teste na Task 2.
- Cache entre aberturas e invalidação: repetidas leituras não devem reescanear o disco, e novos apps aparecem após `invalidate()`; teste na Task 3.

---

### Task 1: Criar o módulo testável de descoberta

**Files:**
- Create: `Catalog.swift`
- Test: `tests/catalog.swift`

**Interfaces:**
- Produces `struct CatalogEntry: Equatable { let url: URL; let name: String; let bundleIdentifier: String? }`.
- Produces `enum AppCatalogDiscovery` com:
  - `static func displayName(for url: URL, fileManager: FileManager = .default) -> String`
  - `static func normalizedBundleIdentifier(for url: URL) -> String?`
  - `static func discover(roots: [URL], extraApps: [URL] = [], maximumDepth: Int = 3, excludedBundleNames: Set<String> = ["DellBar.app"], fileManager: FileManager = .default) -> [CatalogEntry]`

- [ ] **Step 1: Escrever os testes falhos para descoberta**

Criar `tests/catalog.swift` montando uma árvore temporária que cubra:
- `rootA/Top.app` (profundidade 1), `rootA/Dev/Nested.app` (profundidade 2), `rootA/Dev/Tools/Deep.app` (profundidade 3) e `rootA/Dev/Tools/More/TooDeep.app` (profundidade 4);
- `rootA/Dev/Nested.app/Contents/Helpers/Inner.app` (pacote dentro de outro `.app`);
- `rootA/DellBar.app` (deve ser excluído);
- `rootA/.Hidden/Secret.app` (oculto, deve ser ignorado);
- `rootB/NestedCopy.app` com mesmo `CFBundleIdentifier` que `Nested.app` (deduplicado);
- `extraApps` contendo `finderStub` e `rootInexistente`.

```swift
let entries = AppCatalogDiscovery.discover(
    roots: [rootA, rootB, rootInexistente],
    extraApps: [finderStub]
)
let paths = Set(entries.map { $0.url.resolvingSymlinksInPath().standardizedFileURL.path })
precondition(paths.contains(topApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(paths.contains(nestedApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(paths.contains(deepApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(tooDeepApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(innerApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(dellBarApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(hiddenApp.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(!paths.contains(nestedCopy.resolvingSymlinksInPath().standardizedFileURL.path))
precondition(paths.contains(finderStub.resolvingSymlinksInPath().standardizedFileURL.path))
```

- [ ] **Step 2: Executar o teste isolado para confirmar a falha**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/catalog.swift Catalog.swift -o cache/catalog-test && ./cache/catalog-test && echo QA_OK`
Expected: erro de compilação porque `Catalog.swift` ainda não existe.

- [ ] **Step 3: Implementar `CatalogEntry` e `AppCatalogDiscovery` em `Catalog.swift`**

- `displayName(for:fileManager:)`: usa `fileManager.displayName(atPath: url.path)` removendo sufixo `.app` quando presente.
- `normalizedBundleIdentifier(for:)`: lê `Bundle(url: url)?.bundleIdentifier` (ou `Info.plist`) e retorna `lowercased()` quando não vazio.
- `discover(...)`: percorre cada raiz até `maximumDepth` (1 = filhos diretos), ignora itens ocultos, registra `.app` fora de `excludedBundleNames` **sem** descer dentro dele, processa `extraApps` existentes ao final, deduplica por caminho resolvido e por `bundleIdentifier` não vazio mantendo a primeira ocorrência, e ordena por `name.localizedStandardCompare` com `url.path` como desempate.

- [ ] **Step 4: Executar o teste isolado para confirmar que passa**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/catalog.swift Catalog.swift -o cache/catalog-test && ./cache/catalog-test && echo QA_OK`
Expected: saída positiva dos testes de descoberta terminando em `QA_OK`.

### Task 2: Implementar o ranqueamento puro da busca

**Files:**
- Modify: `Catalog.swift`
- Modify: `tests/catalog.swift`

**Interfaces:**
- Consumes `CatalogEntry` da Task 1.
- Produces `enum AppCatalogSearch` com `static func ranked(_ entries: [CatalogEntry], query: String) -> [CatalogEntry]`.

- [ ] **Step 1: Escrever os testes falhos para ranqueamento**

Adicionar em `tests/catalog.swift`:

```swift
let sample = [
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Musical.app"), name: "Musical", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/App Calendar.app"), name: "App Calendar", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Calculator.app"), name: "Calculator", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Notes.app"), name: "Notes", bundleIdentifier: nil),
    CatalogEntry(url: URL(fileURLWithPath: "/Applications/Localizacao.app"), name: "Localização", bundleIdentifier: nil),
]
precondition(AppCatalogSearch.ranked(sample, query: "  CAL ").map(\.name) == ["Calculator", "App Calendar", "Musical"])
precondition(AppCatalogSearch.ranked(sample, query: "localizacao").map(\.name) == ["Localização"])
precondition(AppCatalogSearch.ranked(sample, query: "xyz").isEmpty)
precondition(AppCatalogSearch.ranked(sample, query: "   ").map(\.name) == ["App Calendar", "Calculator", "Localização", "Musical", "Notes"])
```

- [ ] **Step 2: Executar o teste isolado para confirmar a falha**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/catalog.swift Catalog.swift -o cache/catalog-test && ./cache/catalog-test && echo QA_OK`
Expected: falha de compilação porque `AppCatalogSearch` ainda não existe.

- [ ] **Step 3: Implementar `AppCatalogSearch.ranked(_:query:)` em `Catalog.swift`**

- Fazer `trimmingCharacters(in: .whitespacesAndNewlines)` na consulta; se vazia, retornar `entries` ordenado por `name.localizedStandardCompare` e `url.path`.
- Comparar usando opções `[.caseInsensitive, .diacriticInsensitive]` (com locale atual/normalização equivalente) contra `entry.name` e o nome do pacote (`url.deletingPathExtension().lastPathComponent`).
- Atribuir a menor camada encontrada: `0` (prefixo do nome completo), `1` (prefixo de token após separadores como espaço, `-`, `_`, `.`, `/`), `2` (subcadeia no meio).
- Excluir quem não casa em nenhuma camada e ordenar por `(tier, name.localizedStandardCompare, url.path)`.

- [ ] **Step 4: Executar o teste isolado para confirmar que passa**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/catalog.swift Catalog.swift -o cache/catalog-test && ./cache/catalog-test && echo QA_OK`
Expected: saída positiva de descoberta e ranking terminando em `QA_OK`.

### Task 3: Adicionar cache invalidável e integrar no `Controller`, `Launcher` e `build.sh`

**Files:**
- Modify: `Catalog.swift`
- Modify: `main.swift:121-136, 247-295, 342-355, 380-388`
- Modify: `build.sh:20-22`
- Modify: `tests/catalog.swift`

**Interfaces:**
- Consumes `CatalogEntry`, `AppCatalogDiscovery` e `AppCatalogSearch` das Tasks 1–2.
- Produces `final class AppCatalog` com:
  - `init(roots: [URL], extraApps: [URL] = [], maximumDepth: Int = 3, fileManager: FileManager = .default, loader: (([URL], [URL], Int) -> [CatalogEntry])? = nil)`
  - `func entries() -> [CatalogEntry]`
  - `func invalidate()`
  - `func mergedEntries(recent: [URL]) -> [CatalogEntry]`
  - `func ranked(query: String, recent: [URL] = []) -> [CatalogEntry]`
- `Launcher` usa `apps: [CatalogEntry]` e `matches: [CatalogEntry]`, preenche `apps = owner.catalog.mergedEntries(recent: owner.recent())` em `show(_:)` e `matches = AppCatalogSearch.ranked(apps, query: q)` em `filter()`.

- [ ] **Step 1: Escrever os testes falhos para cache, invalidação e merge com recentes**

Adicionar em `tests/catalog.swift`:

```swift
var scans = 0
let catalog = AppCatalog(roots: [tempRoot], extraApps: [finderStub]) { roots, extraApps, maxDepth in
    scans += 1
    return AppCatalogDiscovery.discover(roots: roots, extraApps: extraApps, maximumDepth: maxDepth)
}
let first = catalog.entries()
let second = catalog.entries()
precondition(scans == 1 && first == second)
// Criar tempRoot/Late.app após a primeira leitura
precondition(catalog.entries().count == first.count && scans == 1)
catalog.invalidate()
let reloaded = catalog.entries()
precondition(scans == 2 && reloaded.count == first.count + 1)
let merged = catalog.mergedEntries(recent: [outsideRecentApp, first[0].url])
precondition(merged.filter { $0.url.resolvingSymlinksInPath().standardizedFileURL.path == first[0].url.resolvingSymlinksInPath().standardizedFileURL.path }.count == 1)
precondition(merged.contains(where: { $0.url.resolvingSymlinksInPath().standardizedFileURL.path == outsideRecentApp.resolvingSymlinksInPath().standardizedFileURL.path }))
precondition(catalog.ranked(query: "out", recent: [outsideRecentApp]).first?.url.path == outsideRecentApp.path)
```

- [ ] **Step 2: Executar o teste isolado para confirmar a falha**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/catalog.swift Catalog.swift -o cache/catalog-test && ./cache/catalog-test && echo QA_OK`
Expected: falha de compilação porque `AppCatalog` ainda não existe.

- [ ] **Step 3: Implementar `AppCatalog` em `Catalog.swift`**

- Guardar `[CatalogEntry]?` em memória; carregar uma vez via `loader` (ou `AppCatalogDiscovery.discover`) e retornar o cache nas leituras seguintes até `invalidate()`.
- Em `mergedEntries(recent:)`, combinar `entries()` com entradas derivadas de `recent`, deduplicando por caminho resolvido e por `bundleIdentifier` não vazio (sem duplicar quem já está no catálogo e preservando recentes fora das raízes), ordenando por `name.localizedStandardCompare` e `url.path`.
- Em `ranked(query:recent:)`, retornar `AppCatalogSearch.ranked(mergedEntries(recent: recent), query: query)`.

- [ ] **Step 4: Integrar `Controller`, `Launcher` e `build.sh`**

- `build.sh`: atualizar a compilação para `main.swift Shortcut.swift Catalog.swift`.
- `Controller`: instanciar `let catalog = AppCatalog(roots: ["/Applications", "/System/Applications", "/System/Applications/Utilities", home.path + "/Applications"].map { URL(fileURLWithPath: $0) }, extraApps: [URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")])` e substituir `installed()`.
- Invalidar o catálogo com `catalog.invalidate()` em `didLaunchApplicationNotification` / `didTerminateApplicationNotification` (ou método dedicado no `Controller`), mantendo sem releitura a cada abertura simples do menu e sem invalidar em `filter()`.
- `Launcher`: atualizar `apps`/`matches` para `[CatalogEntry]`, preencher `apps` em `show(_:)` via `owner.catalog.mergedEntries(recent: owner.recent())`, atualizar `filter()` para usar `AppCatalogSearch.ranked(apps, query: q)` e adaptar apenas os acessos `.name` / `.url` ao criar linhas e abrir com Enter/clique, sem tocar em `recentView`, `reloadPlaces`, layout, `pins` ou `launch`.

- [ ] **Step 5: Executar os testes do catálogo isoladamente**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/catalog.swift Catalog.swift -o cache/catalog-test && ./cache/catalog-test && echo QA_OK`
Expected: todos os blocos (descoberta, ranking e cache/invalidação) passam e terminam com `QA_OK`.

- [ ] **Step 6: Executar os testes do atalho isoladamente**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/main.swift Shortcut.swift -o cache/test && ./cache/test && echo QA_OK`
Expected: os dois grupos existentes continuam passando e terminam com `QA_OK`.

### Task 4: Build universal, validação no app real e revisão única

**Files:**
- Verify/Modify only if needed: `Catalog.swift`, `main.swift`, `build.sh`, `tests/catalog.swift`

**Interfaces:**
- Consumes `DellBar.app` compilado pelo `build.sh` e as suítes das Tasks 1–3.

- [ ] **Step 1: Conferir formatação/estilo Swift**

- Verificar se `swift-format` ou equivalente já existe no toolchain; se não existir, revisar manualmente indentação e estilo dos arquivos Swift alterados sem instalar ferramentas externas.

- [ ] **Step 2: Compilar o build universal do app**

Run: `bash build.sh && echo QA_OK`
Expected: geração de `DellBar.app` universal (`x86_64` + `arm64`), assinatura ad-hoc verificada pelo script e `QA_OK`.

- [ ] **Step 3: Reexecutar cada teste isoladamente após o código final**

Run: `swiftc -O -module-cache-path "$PWD/cache" tests/catalog.swift Catalog.swift -o cache/catalog-test && ./cache/catalog-test && echo QA_OK`
Run: `swiftc -O -module-cache-path "$PWD/cache" tests/main.swift Shortcut.swift -o cache/test && ./cache/test && echo QA_OK`
Expected: ambos passam com saída integral e `QA_OK`.

- [ ] **Step 4: Validar no app real e registrar qualquer limitação visual**

- Executar `DellBar.app` a partir do worktree apenas para inspeção controlada do catálogo/busca e encerrar a instância de teste ao final.
- Conferir: menu abre sem erro, apps em subpastas aparecem, busca por prefixo vem antes de ocorrência no meio, `Finder` aparece, `DellBar.app` não aparece, recentes/fixos e abertura continuam funcionando.
- Se não for possível observar visualmente cliques/renderização nesta sessão, declarar a pendência `[visual]` explicitamente sem inventar validação.

- [ ] **Step 5: Revisão final somente leitura**

- Conferir `git status`, `git diff --check` e escopo no `quality.py`.
- Solicitar revisão única ao agente `revisor-qualidade` passando o objetivo, critérios C1–C5, arquivos alterados, saídas dos testes/build e eventuais pendências.
- Não fazer commit automático, merge em `main` nem publicação sem aprovação explícita.

## Self-Review

- **C1 (apps em subpastas):** coberto na Task 1 (`AppCatalogDiscovery.discover`) e integração na Task 3.
- **C2 (evitar releituras repetidas):** coberto na Task 3 (`AppCatalog` em memória + `invalidate()`).
- **C3 (priorizar prefixos na busca):** coberto na Task 2 (`AppCatalogSearch.ranked`) e integração no `Launcher.filter()` na Task 3.
- **C4 (preservar abrir, fixar, recentes, excluir DellBar):** coberto pelas exclusões explícitas em `AppCatalogDiscovery`, preservação de `mergedEntries(recent:)` e validação na Task 4.
- **C5 (testes unitários focados):** coberto por `tests/catalog.swift` nas Tasks 1–3 e preservação de `tests/main.swift`.
- **Review Focus:** todos os cinco cenários críticos possuem testes correspondentes nas Tasks 1–3.
