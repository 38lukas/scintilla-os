#!/usr/bin/env bash
# Testablauf für "scintilla-orbit --demo-console": farbige Ausgabe, Fortschrittszeile, Fragen wie ask() der
# Scintilla-Skripte und ein Passwort-Prompt wie bei sudo. Ändert nichts und ruft kein sudo auf.
set -uo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

if [[ -t 1 ]]; then
  readonly C_ACCENT=$'\033[1;38;2;226;121;78m' C_GREEN=$'\033[1;38;2;169;188;133m'
  readonly C_YELLOW=$'\033[1;38;2;230;203;120m' C_DIM=$'\033[38;2;107;101;96m' C_BOLD=$'\033[1m' C_RESET=$'\033[0m'
else
  readonly C_ACCENT='' C_GREEN='' C_YELLOW='' C_DIM='' C_BOLD='' C_RESET=''
fi

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Stellt eine Frage wie die Scintilla-Skripte und legt die Antwort in $answer ab (Frage, Tasten).
ask() {
  printf '%s[?]%s %s%s%s%s ' "$C_ACCENT" "$C_RESET" "$C_BOLD" "$1" "$C_RESET" "${2:+ [$2]}"
  answer=""
  read -r answer || true
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

trap 'ask "Press Enter to close." ""' EXIT

printf '%s── Demo flow ────────────────────────────────────────────%s%s terminal %s%s\n' \
  "$C_ACCENT" "$C_RESET" "$C_DIM" "$(tput cols 2>/dev/null || echo '?')" "$C_RESET"
printf '%s%-8s%s%-12s %s\n' "$C_GREEN" "[OK]" "$C_RESET" Colors "true color, bold and dim"
printf '%s%-8s%s%s%-12s %s%s\n' "$C_YELLOW" "[WARN]" "$C_RESET" "$C_BOLD" Example "a warning line" "$C_RESET"
printf '%s%-8s%s%s\n' "$C_DIM" "[Info]" "$C_RESET" "standard colors: $(tput setaf 2)green$(tput sgr0) $(tput setaf 4)blue$(tput sgr0)"
for percent in 0 25 50 75 100; do
  printf '\r:: demo-package  [%-20s] %3d%%\033[K' "$(printf '%*s' $((percent / 5)) '' | tr ' ' '#')" "$percent"
  sleep 0.1
done
printf '\n'

ask "Install demo packages?" a/y/N/l
printf 'answer=<%s>\n' "$answer"

# Wie sudo: Echo aus, dann der Prompt, dann lesen.
stty -echo
printf '[sudo] password for %s: ' "${USER:-demo}"
read -r password || true
stty echo
printf '\npassword received (%d characters)\n' "${#password}"

ask "Finish the demo?" y/N
printf 'finish=<%s>\n' "$answer"
