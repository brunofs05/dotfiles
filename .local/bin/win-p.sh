#!/bin/bash
# Win+P estilo Windows para niri: notebook / externo / estender / espelhar.
# Usa o wofi como menu, `niri msg output` para aplicar e wl-mirror para espelhar.
# Mudanças aqui são temporárias (valem até o próximo hotplug/reload). Para fixar
# resolução, escala e posição use o kanshi (~/.config/kanshi/config).

INTERNAL=eDP-1

# Lista "nome largura" de cada saída conectada (ligada ou não), externas primeiro.
outputs() {
  niri msg --json outputs | python3 -c '
import json, sys
for name, o in json.load(sys.stdin).items():
    modes = o.get("modes") or []
    pref = next((m for m in modes if m.get("is_preferred")), modes[0] if modes else {"width": 0})
    print(name, pref["width"])
'
}

EXT=$(outputs | grep -v "^$INTERNAL " | head -1)
EXT_NAME=${EXT%% *}
EXT_W=${EXT##* }

stop_mirror() { pkill -x wl-mirror 2>/dev/null; }

# TVs e monitores 4K ficam minúsculos em escala 1: escolhe 2 para >=3840 px, 1.25 para 2560+.
auto_scale() {
  local s=1
  ((EXT_W >= 3840)) && s=2
  ((EXT_W >= 2560 && EXT_W < 3840)) && s=1.25
  niri msg output "$EXT_NAME" scale "$s"
}

ext_on() { niri msg output "$EXT_NAME" on; auto_scale; }

# O menu sempre aparece (feedback visível mesmo sem externo; sem notificador instalado).
if [[ -z $EXT_NAME ]]; then
  CHOSEN=$(printf '%s\n' "Somente notebook" |
    wofi --dmenu -p "Sem externo conectado:") || exit 0
else
  CHOSEN=$(printf '%s\n' \
    "Estender (externo à direita)" \
    "Estender (externo acima)" \
    "Espelhar (notebook no externo)" \
    "Somente externo" \
    "Somente notebook" |
    wofi --dmenu -p "Telas ($EXT_NAME):") || exit 0
fi

# Tamanho lógico (já com escala) de uma saída ligada: logical <nome> width|height
logical() {
  niri msg --json outputs | python3 -c "
import json, sys
o = json.load(sys.stdin)['$1']
print(o['logical']['$2'] if o.get('logical') else 0)"
}

case "$CHOSEN" in
  "Somente notebook")
    stop_mirror
    niri msg output "$INTERNAL" on
    [[ -n $EXT_NAME ]] && niri msg output "$EXT_NAME" off
    ;;
  "Somente externo")
    stop_mirror
    ext_on
    niri msg output "$EXT_NAME" position set 0 0
    niri msg output "$INTERNAL" off
    ;;
  "Estender (externo à direita)")
    stop_mirror
    niri msg output "$INTERNAL" on
    niri msg output "$INTERNAL" position set 0 0
    ext_on
    niri msg output "$EXT_NAME" position set "$(logical "$INTERNAL" width)" 0
    ;;
  "Estender (externo acima)")
    stop_mirror
    niri msg output "$INTERNAL" on
    ext_on
    niri msg output "$EXT_NAME" position set 0 0
    niri msg output "$INTERNAL" position set 0 "$(logical "$EXT_NAME" height)"
    ;;
  "Espelhar (notebook no externo)")
    stop_mirror
    niri msg output "$INTERNAL" on
    ext_on
    niri msg output "$EXT_NAME" position set "$(logical "$INTERNAL" width)" 0
    # Janela do wl-mirror em tela cheia no externo, mostrando o notebook.
    setsid -f wl-mirror --fullscreen-output "$EXT_NAME" "$INTERNAL" >/dev/null 2>&1
    ;;
esac
