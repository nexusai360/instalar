#!/bin/bash
# Nexus Workflow do time: o comando único, do Mac vazio ao Claude Code aberto (instalador guiado).
# Público e sem segredo nem endereço: mora no repositório nexusai360/instalar com o marcador __HUB__, e o Nexus Hub o
# serve trocando o marcador pela própria origem:
#   curl -fsSL https://<hub>/instalar | bash
# Passo 1 (quem é você, pelo Hub) e passo 2 (GitHub da ficha) aqui, só com o que o macOS já tem; os passos 3 a 6 no
# instalar.sh do pacote privado. Tudo dentro de uma função: download cortado não roda pela metade.
# Spec: docs/demandas/2026-12-19-instalador-guiado/SPEC.md (D1 a D7, D14).
set -eo pipefail
TTY="${NEXUS_TTY:-/dev/tty}"

# >>> guia
# Visual guiado (instalador guiado): Passo X de N, uma linha do que acontece, ⏳ ✓ ✗. Cor só com terminal. O mesmo
# bloco no iniciador e no instalar.sh (testes/instalador/guia.test.mjs).
if [ -t 1 ]; then COR_T=$'\033[1m'; COR_OK=$'\033[32m'; COR_ERRO=$'\033[31m'; COR_FIM=$'\033[0m'; else COR_T=""; COR_OK=""; COR_ERRO=""; COR_FIM=""; fi
passo() { printf '\n%sPasso %s de %s · %s%s\n' "$COR_T" "$1" "$2" "$3" "$COR_FIM"; }
fazendo() { printf '⏳ %s\n' "$1"; }
feito() { printf '%s✓%s %s\n' "$COR_OK" "$COR_FIM" "$1"; }
aviso() { printf '  %s\n' "$1"; }
falha() { printf '%s✗%s %s\n' "$COR_ERRO" "$COR_FIM" "$1"; exit 1; }
# A senha do Mac uma vez (spec D7): só conta de administrador; confirmada, fica viva até o fim por um laço que morre com
# o script (saída em /dev/null: nada segura o terminal). Já confirmada (o iniciador antes do instalar.sh): não pede.
senha_do_mac() {
  sudo -n true 2>/dev/null && return 0
  id -Gn 2>/dev/null | tr ' ' '\n' | grep -qx admin || falha "Esta conta do Mac não é de administrador. Peça a um administrador do Mac. O Nexus Workflow não foi instalado."
  aviso "O Mac pede a sua senha de login uma vez (ela não aparece enquanto você digita)."
  sudo -v < "${NEXUS_TTY:-/dev/tty}" || falha "Senha do Mac não confirmada. Rode o comando de novo."
  ( while kill -0 "$$" 2>/dev/null; do sudo -n true; sleep 50; done ) >/dev/null 2>&1 &
  export NEXUS_SUDO_LACO=$!
}
# Solta a senha antes do Claude Code e em toda saída (revisão do plano, C1: o `exec` não roda trap, e o laço seguiria
# renovando o sudo durante a sessão sem confirmações). Só quem abriu o laço solta: sem laço, nada a fazer.
soltar_senha() {
  [ -n "${NEXUS_SUDO_LACO:-}" ] || return 0
  kill "$NEXUS_SUDO_LACO" 2>/dev/null || true # motivo: o laço pode já ter acabado
  NEXUS_SUDO_LACO=""
  sudo -k 2>/dev/null || true # motivo: sem senha guardada, nada a soltar
}
# Livro do que esta instalação pôs no Mac (spec D18): uma linha por item, só o que não existia antes; o desfazer do
# instalar.sh lê de trás para a frente.
anotar() { mkdir -p "$HOME/.nexus-workflow"; grep -qxF "$1" "$HOME/.nexus-workflow/feito.txt" 2>/dev/null || printf '%s\n' "$1" >> "$HOME/.nexus-workflow/feito.txt"; }
# Nada calado (entrada única, spec 2026-12-24, D7). O motivo de uma falha: a última linha útil, sem controle nem cor, até
# 160 caracteres, com o que parece segredo coberto. Ponto cego escrito: segredo solto, sem nome ao lado, passaria.
limpar_saida() {
  LC_ALL=C tr -d '\000-\010\013-\037\177' | sed -E -e 's/\[[0-9;]*m//g' | grep -v '^[[:space:]]*$' | tail -n 1 | sed -E \
    -e 's#://[^/@[:space:]]+@#://***@#g' -e 's/([Bb][Ee][Aa][Rr][Ee][Rr])[[:space:]]+[^[:space:]]+/\1 ***/g' -e 's/gh[a-z]_[A-Za-z0-9]+/***/g' \
    -e "s/(([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Nn][Hh][Aa]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy])[\"']?[[:space:]]*[=:][[:space:]]*[\"']?)[^[:space:]\"',]+/\\1***/g" | cut -c1-160
}
# Roda guardando a saída: `rodar` para na falha, `tentar` avisa e devolve 1. Os dois dizem o motivo e o próximo passo.
SAIDA=""
motivo_da_saida() { local m; m="$(printf '%s\n' "$SAIDA" | limpar_saida || true)"; printf '%s' "${m:+ ($m)}"; }
rodar() { local frase="$1" depois="$2"; shift 2; SAIDA="$("$@" 2>&1)" || falha "$frase$(motivo_da_saida). $depois"; }
tentar() { local frase="$1" depois="$2"; shift 2; SAIDA="$("$@" 2>&1)" || { aviso "$frase$(motivo_da_saida). $depois"; return 1; }; }
# O ✓ de quem confere na hora.
conferido() { local frase="$1"; shift; "$@" >/dev/null 2>&1 || return 1; feito "$frase"; }
# <<< guia

principal() {
  local REPO="nexusai360/nexus-workflow-time"
  local HUB="${NEXUS_HUB:-__HUB__}"
  local TOTAL=6
  local PASTA="$HOME/.nexus-workflow"
  local ESTADO="$PASTA/instalacao.json"
  # Espera do Hub: 10 min, consulta a cada 2 s (o teste encurta).
  local ESPERA="${NEXUS_ESPERA_HUB:-600}" INTERVALO="${NEXUS_INTERVALO:-2}"
  # Onde o instalador do Homebrew deixa o brew (o teste aponta para o dublê).
  local BREWS="${NEXUS_BREWS:-/opt/homebrew/bin/brew /usr/local/bin/brew}"
  local SEM_CADASTRO="Você não tem cadastro ativo no Nexus Hub. Peça o convite ao administrador. Nada foi instalado."
  local NAO_INSTALADO="O Nexus Workflow não foi instalado."
  local DEZ_MIN="A entrada no Nexus Hub não foi concluída em 10 minutos."
  tem() { command -v "$1" >/dev/null 2>&1; }
  # Campo de texto e campo numérico de um JSON plano (sem jq no Mac vazio).
  campo() { printf '%s' "$1" | tr -d '\n' | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\"\\([^\"]*\\)\".*/\\1/p"; }
  numero() { printf '%s' "$1" | tr -d '\n' | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\\([0-9][0-9]*\\).*/\\1/p"; }
  escapar() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
  # Linha no ~/.zprofile, uma vez só (acréscimo: nada do perfil se apaga). O Homebrew não grava o PATH sozinho.
  perfil() {
    [ -f "$HOME/.zprofile" ] || { touch "$HOME/.zprofile"; anotar "zprofile"; }
    grep -qxF "$1" "$HOME/.zprofile" || { printf '%s\n' "$1" >> "$HOME/.zprofile"; anotar "perfil $1"; }
  }
  achar_brew() {
    local b
    for b in $BREWS; do
      if [ -x "$b" ]; then eval "$("$b" shellenv)"; perfil "eval \"\$($b shellenv)\""; return 0; fi
    done
    return 1
  }
  # Pedido ao Hub: método, caminho, corpo (POST) ou cabeçalho (GET). CORPO e CODIGO ficam neste shell.
  hub() {
    local arq; arq="$(mktemp)"
    if [ "$1" = POST ]; then
      CODIGO="$(printf '%s' "$3" | curl -sS -o "$arq" -w '%{http_code}' -X POST -H 'content-type: application/json' --data-binary @- "$HUB$2" 2>/dev/null)" || CODIGO=000 # motivo: o 000 vira "O Nexus Hub não respondeu"
    else
      # O cabeçalho com o segredo da consulta vai por arquivo (600), nunca na linha de comando: o `ps` mostra o argv.
      local cab; cab="$(mktemp)"; chmod 600 "$cab"; printf '%s\n' "$3" > "$cab"
      CODIGO="$(curl -sS -o "$arq" -w '%{http_code}' -H "@$cab" "$HUB$2" 2>/dev/null)" || CODIGO=000 # motivo: a consulta se repete até o prazo
      rm -f "$cab"
    fi
    CORPO="$(cat "$arq")"; rm -f "$arq"
  }
  hub_fora() { falha "O Nexus Hub não respondeu. Rode o comando de novo. Nada foi instalado."; }

  trap 'soltar_senha; rm -f "${TMP_INSTALAR:-}"' EXIT
  printf '%sNexus Workflow · instalação%s\n' "$COR_T" "$COR_FIM"
  [ "$(uname)" = "Darwin" ] || falha "O Nexus Workflow pede um Mac. Nada foi instalado."
  # O Hub troca o marcador pela origem dele (GET /instalar); direto do GitHub ele fica. Sem citar o marcador aqui: o
  # Hub o trocaria também nesta linha.
  case "$HUB" in https://*|http://*) ;; *) falha "Use o comando do Nexus Hub que o administrador enviou: curl -fsSL https://<hub>/instalar | bash. Nada foi instalado." ;; esac

  # 1. Quem é você: a entrada no Nexus Hub, antes de qualquer instalação (spec D3).
  passo 1 "$TOTAL" "Quem é você"
  local NOME="" GH_LOGIN="" GH_ID="" ACEITE=""
  local salvo=""; [ -f "$ESTADO" ] && salvo="$(cat "$ESTADO")"
  # O GitHub de quem estava neste Mac: só ele sai no passo 2, na troca de pessoa (entrada única, D10).
  local gh_anterior; gh_anterior="$(campo "$salvo" trocaDeGithub)"
  local vence; vence="$(numero "$salvo" tokenVence)"
  # Rodada de novo: Mac já conectado ao juiz, ou a rodada anterior caiu no meio com o token ainda válido. Nada a pedir.
  if grep -q '"conectado": *true' <<< "$salvo" || { [ -n "$(campo "$salvo" token)" ] && [ "${vence:-0}" -gt "$(date +%s)" ]; }; then
    NOME="$(campo "$salvo" nome)"; GH_LOGIN="$(campo "$salvo" githubLogin)"; GH_ID="$(numero "$salvo" githubId)"
    # Só o arquivo deste Mac diz quem é: quem confere a conta é o servidor, no passo 4.
    aviso "Olá, $NOME."
  else
    trap 'printf "\n"; aviso "Instalação interrompida. Nada foi instalado."; exit 130' INT
    # O Hub recusa (422) o nome acima de 120 caracteres.
    local computador; computador="$(scutil --get ComputerName 2>/dev/null || hostname)"; computador="${computador:0:120}"
    hub POST /v1/time/instalacao "{\"computador\":\"$(escapar "$computador")\"}"
    case "$CODIGO" in
      200|201) ;;
      429) falha "Muitas tentativas. Tente de novo em 10 minutos. Nada foi instalado." ;;
      *) hub_fora ;;
    esac
    local ID CODIGO_HUB URL CONSULTA
    ID="$(campo "$CORPO" id)"; CODIGO_HUB="$(campo "$CORPO" codigo)"; URL="$(campo "$CORPO" url)"; CONSULTA="$(campo "$CORPO" consulta)"
    [ -n "$ID" ] && [ -n "$CODIGO_HUB" ] && [ -n "$URL" ] && [ -n "$CONSULTA" ] || hub_fora
    case "$URL" in /*) URL="$HUB$URL" ;; esac
    aviso "Seu código: $CODIGO_HUB"
    fazendo "Abrindo o Nexus Hub no navegador. Entre, cole o código e aceite os Termos."
    open "$URL" >/dev/null 2>&1 || aviso "Abra no navegador: $URL"
    local inicio estado; inicio="$(date +%s)"
    while :; do
      hub GET "/v1/time/instalacao/$ID" "x-consulta: $CONSULTA"
      estado="$(campo "$CORPO" estado)"
      case "$CODIGO:$estado" in
        200:conectada) break ;;
        200:recusada) falha "$SEM_CADASTRO" ;;
        200:vencida) aviso "$DEZ_MIN"; falha "$SEM_CADASTRO" ;;
        200:*|000:*|5??:*|429:*) ;;
        *) hub_fora ;;
      esac
      if [ $(( $(date +%s) - inicio )) -ge "$ESPERA" ]; then aviso "$DEZ_MIN"; falha "$SEM_CADASTRO"; fi
      sleep "$INTERVALO"
    done
    NOME="$(campo "$CORPO" nome)"; GH_LOGIN="$(campo "$CORPO" githubLogin)"; GH_ID="$(numero "$CORPO" githubId)"
    ACEITE="$(campo "$CORPO" termosAceitosEm)"
    local TOKEN VENCE; TOKEN="$(campo "$CORPO" tokenDeInstalacao)"; VENCE="$(numero "$CORPO" tokenVence)"
    [ -n "$NOME" ] && [ -n "$TOKEN" ] || hub_fora
    # O contrato com o instalar.sh (spec D5): pasta 700, arquivo 600.
    mkdir -p "$PASTA"; chmod 700 "$PASTA"
    # Outra pessoa neste Mac: o arquivo de quem estava fica ao lado, e o `wf pronto` monta a troca (uma regra só, a dele).
    # Já havia um: a troca anterior não terminou, e vale quem estava primeiro.
    local antes_nome antes_gh; antes_nome="$(campo "$salvo" nome)"; antes_gh="$(campo "$salvo" githubLogin)"
    if [ -n "$antes_nome" ] && [ "$antes_nome" != "$NOME" ]; then
      gh_anterior="$gh_anterior,$antes_gh"
      [ -e "$PASTA/instalacao-anterior.json" ] || ( umask 077; printf '%s\n' "$salvo" > "$PASTA/instalacao-anterior.json" )
    fi
    # Campo a campo pelo mesmo formato (o printf repete o formato para cada par).
    texto() { printf '"%s"' "$(escapar "$1")"; }
    ( umask 077
      { printf '{\n  "versao": 1'
        printf ',\n  "%s": %s' nome "$(texto "$NOME")" githubLogin "$(texto "$GH_LOGIN")" githubId "${GH_ID:-null}" \
          termosAceitosEm "$(texto "$ACEITE")" token "$(texto "$TOKEN")" tokenVence "${VENCE:-0}" conectado false \
          instalado "$(grep -q '"instalado": *true' <<< "$salvo" && echo true || echo false)"
        printf '\n}\n'; } > "$ESTADO" )
    chmod 600 "$ESTADO"
    trap - INT
    feito "$NOME · time Nexus · ativo" # conferido: o Hub respondeu "conectada" agora
  fi
  if [ -n "$ACEITE" ]; then feito "Termos de Uso aceitos em $ACEITE"; fi # conferido: a data veio do Hub agora

  # 2. O GitHub da ficha do Hub (spec D6).
  passo 2 "$TOTAL" "GitHub"
  [ -n "$GH_LOGIN" ] || falha "Sua ficha no Nexus Hub não tem GitHub. Peça ao administrador para cadastrar em Acessos de Desenvolvimento. $NAO_INSTALADO"
  tem gh || achar_brew || true
  if ! tem gh; then
    senha_do_mac
    if ! tem brew; then
      fazendo "Instalando o Homebrew, o instalador de programas do Mac."
      NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" < "$TTY" >/dev/null \
        || falha "O Homebrew não instalou. Rode o comando de novo."
      anotar "brew"
      achar_brew || true
    fi
    fazendo "Instalando o GitHub no Terminal."
    brew install gh >/dev/null || falha "O GitHub no Terminal não instalou. Rode o comando de novo."
    anotar "formula gh"
  fi
  local minusc; minusc="$(printf '%s' "$GH_LOGIN" | tr '[:upper:]' '[:lower:]')"
  # A conta ativa no gh, em `atual`. O motivo vai por arquivo: o aviso de versão nova do gh sai na mesma saída de erro.
  local atual="" erro_gh; erro_gh="$(mktemp)"
  ler_conta() {
    atual="$(gh api user --jq '.login + " " + (.id|tostring)' 2>"$erro_gh")" || { SAIDA="$(cat "$erro_gh")"; falha "O GitHub não respondeu$(motivo_da_saida). Rode o comando de novo."; }
    atual="$(printf '%s' "$atual" | tr '[:upper:]' '[:lower:]')"
  }
  if gh auth status >/dev/null 2>&1; then
    ler_conta
    # A conta da ficha entre várias do gh: troca para ela.
    if [ "${atual%% *}" != "$minusc" ] && gh auth switch -h github.com -u "$GH_LOGIN" >/dev/null 2>&1; then ler_conta; fi
    # O GitHub que sobrou da pessoa anterior sai; qualquer outro segue recusado abaixo.
    local deixou="${atual%% *}"
    if [ -n "$deixou" ] && [ "$deixou" != "$minusc" ]; then
      case ",$(printf '%s' "$gh_anterior" | tr '[:upper:]' '[:lower:]')," in
        *",$deixou,"*)
          local motivo_gh
          motivo_gh="$(gh auth logout -h github.com -u "$deixou" 2>&1)" || falha "Não foi possível tirar o GitHub $deixou deste Mac${motivo_gh:+ (${motivo_gh##*$'\n'})}. Fale com o administrador."
          atual="" ;;
      esac
    fi
  fi
  if [ -z "$atual" ]; then
    fazendo "Entrando no GitHub. O código do GitHub aparece aqui; cole no site que abriu."
    gh auth login -h github.com -p https -w < "$TTY" || falha "A entrada no GitHub não foi concluída. Rode o comando de novo."
    ler_conta
  fi
  if [ "${atual%% *}" != "$minusc" ] || { [ -n "$GH_ID" ] && [ "${atual#* }" != "$GH_ID" ]; }; then
    falha "Este Mac está no GitHub ${atual%% *}; a sua ficha tem $GH_LOGIN. Fale com o administrador. $NAO_INSTALADO"
  fi
  local erro
  if ! erro="$(gh api "repos/$REPO" --silent 2>&1)"; then
    case "$erro" in
      *"Not Found"*|*404*) falha "O GitHub $GH_LOGIN ainda não tem acesso ao Nexus Workflow. Fale com o administrador. $NAO_INSTALADO" ;;
      *) falha "Sem conexão com o GitHub. Rode o comando de novo." ;;
    esac
  fi
  feito "GitHub conectado" # conferido: a conta e o acesso ao pacote, acima

  # 3 a 6: o instalar.sh do pacote privado. Global, não local: o trap de saída roda depois da função.
  TMP_INSTALAR="$(mktemp)"
  gh api "repos/$REPO/contents/instalar.sh" -H "Accept: application/vnd.github.raw" > "$TMP_INSTALAR" || falha "Sem conexão com o GitHub. Rode o comando de novo."
  # Pacote do time ainda sem o guiado (a publicação do iniciador vem antes da do pacote): parar, nunca o caminho antigo.
  grep -qx '# nexus-guiado: 1' "$TMP_INSTALAR" || falha "O Nexus Workflow está sendo atualizado. Rode o comando de novo em alguns minutos."
  NEXUS_GUIADO=1 bash "$TMP_INSTALAR" < "$TTY"
}

principal "$@"
