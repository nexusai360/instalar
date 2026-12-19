#!/bin/bash
# Nexus Workflow do time: o comando único, do Mac vazio ao login no Nexus Hub. Público e sem segredo: mora sozinho no
# repositório nexusai360/instalar e roda por
#   curl -fsSL https://raw.githubusercontent.com/nexusai360/instalar/main/instalar.sh | bash
# Confere e instala o Homebrew e o gh, entra no GitHub pelo navegador, confere o acesso ao pacote privado e roda o
# instalar.sh dele (molde/instalar-time.sh), que faz o resto. Tudo dentro de uma função: o bash só executa depois de
# ler o script inteiro, então download cortado não roda pela metade.
set -eo pipefail

principal() {
  local REPO="nexusai360/nexus-workflow-time"
  local TTY="${NEXUS_TTY:-/dev/tty}"
  # Onde o instalador do Homebrew deixa o brew (o teste aponta para o dublê).
  local BREWS="${NEXUS_BREWS:-/opt/homebrew/bin/brew /usr/local/bin/brew}"
  diga() { printf '%s\n' "$1"; }
  tem() { command -v "$1" >/dev/null 2>&1; }
  # Linha no ~/.zprofile, uma vez só (acréscimo: nada do perfil se apaga). O Homebrew não grava o PATH sozinho.
  perfil() { touch "$HOME/.zprofile"; grep -qxF "$1" "$HOME/.zprofile" || printf '%s\n' "$1" >> "$HOME/.zprofile"; }
  # O brew já instalado fora do PATH (terminal novo): entra no PATH desta execução e no perfil.
  achar_brew() {
    local b
    for b in $BREWS; do
      if [ -x "$b" ]; then eval "$("$b" shellenv)"; perfil "eval \"\$($b shellenv)\""; return 0; fi
    done
    return 1
  }

  # 1. Homebrew e gh, só o que falta.
  tem gh || [ "$(uname)" != "Darwin" ] || achar_brew || true
  if ! tem gh; then
    if [ "$(uname)" != "Darwin" ]; then diga "Instale o gh (GitHub CLI) e rode de novo."; exit 1; fi
    if ! tem brew; then
      diga "Instalando o Homebrew (o Mac pede a senha uma vez)."
      /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" < "$TTY"
      achar_brew || true
    fi
    diga "Instalando o gh (GitHub CLI)."
    brew install gh
  fi

  # 2. O GitHub: o navegador abre para entrar.
  if ! gh auth status >/dev/null 2>&1; then
    diga "Entre com a sua conta do GitHub."
    gh auth login -h github.com -p https -w < "$TTY"
  fi

  # 3. O acesso ao pacote privado.
  local erro
  if ! erro="$(gh api "repos/$REPO" --silent 2>&1)"; then
    case "$erro" in
      *"Not Found"*|*404*) diga "Sem acesso ao Nexus Workflow. Peça ao administrador para liberar o GitHub $(gh api user --jq .login 2>/dev/null || echo "desta conta").";;
      *) diga "Sem conexão com o GitHub. Rode o comando de novo.";;
    esac
    exit 1
  fi

  # 4. O instalador privado, que instala, atualiza e faz a entrada no Nexus Hub.
  # Global, não local: o trap de saída roda depois da função e ainda enxerga o caminho.
  TMP_INSTALAR="$(mktemp)"
  trap 'rm -f "$TMP_INSTALAR"' EXIT
  gh api "repos/$REPO/contents/instalar.sh" -H "Accept: application/vnd.github.raw" > "$TMP_INSTALAR"
  bash "$TMP_INSTALAR" < "$TTY"
}

principal "$@"
