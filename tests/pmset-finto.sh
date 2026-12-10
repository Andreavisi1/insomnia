#!/bin/sh
# pmset finto per le prove: tiene SleepDisabled in un file invece di cambiare il Mac.
STATO="$(dirname "$0")/stato"
case "$1" in
  -g) printf 'System-wide power settings:\n SleepDisabled\t\t%s\n' "$(cat "$STATO" 2>/dev/null || echo 0)" ;;
  -a) [ "$2" = disablesleep ] && echo "$3" > "$STATO" ;;
  sleepnow) echo dormito >> "$(dirname "$0")/dormite" ;;
  *) exit 1 ;;
esac
