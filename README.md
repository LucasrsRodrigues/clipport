<p align="center">
  <img src="docs/images/banner.png" alt="Clipport, histórico da área de transferência para macOS" width="100%">
</p>

<p align="center">
  <a href="https://github.com/LucasrsRodrigues/clipport/releases/latest"><b>Baixar o .dmg</b></a> ·
  macOS 15 ou mais novo · Apple silicon e Intel · GPL-3.0
</p>

O **Clipport** guarda tudo o que você copia no Mac (texto, links, cores, código, imagens e arquivos) e mostra numa prateleira de cartões na parte de baixo da tela. Escrito em Swift e SwiftUI, vive na barra de menus, funciona offline e não tem servidor nem conta.

<p align="center">
  <img src="docs/images/prateleira.png" alt="Prateleira de cartões com o histórico" width="100%">
</p>

## O que ele faz

- **Prateleira em qualquer app:** ⇧⌘V abre o histórico na tela do cursor; ↩ cola no app da frente, ⇧↩ cola como texto simples e ⌘1–9 cola direto pelo número.
- **Busca** em texto, links e nomes de arquivo, com filtros por tipo, app de origem, pinboard e data (`tipo:`, `app:`, `pin:`, `data:` com Tab para completar).
- **Pinboards** com cor para guardar o que importa (Trabalho, Snippets…). Itens fixados nunca expiram; arraste cartões para as abas e reordene as abas.
- **Pré-visualizar, editar e renomear** cartões (Espaço, ⌘E, ⌘R), com ⌘Z para desfazer uma exclusão.
- **Pilha** (⇧⌘C): junte vários itens e cole um por vez com ⌘V, na ordem, em qualquer app. Ou cole tudo de uma vez com ⌃⌥⌘V.
- **Privacidade:** senhas e códigos marcados como confidenciais (Keyport, 1Password, Senhas) nunca entram. Dá para ignorar apps, pausar a captura (⌘T) e limitar o tamanho dos itens.

<p align="center">
  <img src="docs/images/pilha.png" alt="Pilha para colar em sequência" width="36%">
  &nbsp;
  <img src="docs/images/ajustes.png" alt="Ajustes" width="44%">
</p>

## Instalação

1. Baixe o `Clipport-<versão>.dmg` na página de [Releases](https://github.com/LucasrsRodrigues/clipport/releases/latest).
2. Abra o `.dmg` e arraste o **Clipport** para **Aplicativos**.
3. Na primeira vez, o macOS bloqueia a abertura (veja abaixo).
4. A janela de boas-vindas pede a permissão de **Acessibilidade**, que o Clipport usa para mandar ⌘V ao app da frente. Sem ela, os itens só vão para a área de transferência.

### Por que o macOS avisa na primeira vez

O Clipport ainda não é assinado com um certificado Developer ID nem notarizado pela Apple (isso exige a conta paga do Apple Developer Program). O app é assinado localmente (“ad-hoc”), então o Gatekeeper mostra que não consegue verificá-lo. Para liberar:

1. Abra o Clipport uma vez e feche o aviso.
2. Vá em **Ajustes do Sistema → Privacidade e Segurança**, role até o aviso sobre o Clipport e clique em **Abrir Mesmo Assim**.

Ou, pelo Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Clipport.app
```

Confira o arquivo baixado com o `.sha256` publicado junto:

```bash
shasum -a 256 -c Clipport-1.0.0.dmg.sha256
```

Com a assinatura ad-hoc, a permissão de Acessibilidade pode ser pedida de novo depois de cada atualização.

## Atalhos

| Onde | Ação | Atalho |
|---|---|---|
| De qualquer app | Abrir a prateleira · Abrir a Pilha | ⇧⌘V · ⇧⌘C (configuráveis) |
| Com a Pilha aberta | Colar o próximo · Colar tudo | ⌘V · ⌃⌥⌘V |
| Prateleira | Colar · texto simples · pelo número | ↩ · ⇧↩ · ⌘1–9 |
| Prateleira | Pré-visualizar · Editar · Renomear | Espaço · ⌘E · ⌘R |
| Prateleira | Buscar · Ir para o item | ⌘F · ⌘G |
| Prateleira | Pinboard anterior · próximo · Novo pinboard | ⌘← · ⌘→ · ⇧⌘N |
| Prateleira | Adicionar à Pilha · Pausar captura · Ajustes | ⇧⌘C · ⌘T · ⌘, |

## Compilar a partir do código

Requisitos: macOS 15 ou mais novo, Xcode 16 ou mais novo e [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/LucasrsRodrigues/clipport.git
```

```bash
cd clipport && xcodegen generate && open Clipport.xcodeproj
```

Se o `xcode-select` apontar para as Command Line Tools, exporte `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` antes dos comandos.

### Testes

```bash
swift test
```

### Gerar o .dmg

```bash
scripts/release.sh
```

Compila em modo Release para Apple silicon e Intel e cria `dist/Clipport-<versão>.dmg` e o `.sha256`. A versão vem de `CFBundleShortVersionString` em `project.yml`.

### Ver as telas com dados de exemplo

```bash
build.noindex/Build/Products/Debug/Clipport.app/Contents/MacOS/Clipport --demo
```

Abre com o histórico do design, em memória, sem tocar no seu. Aceita `--appearance dark`, `--stack`, `--paused`, `--settings general|shortcuts|privacy|advanced` e `--welcome`.

## Licença

[GPL-3.0](LICENSE).
