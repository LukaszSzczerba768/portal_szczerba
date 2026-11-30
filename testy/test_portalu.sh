#!/usr/bin/env bash
# Test portalu po wdrozeniu (wspolne kryteria testow projektu), z ponowieniami:
#   GET /                -> kod 200, tresc zawiera nazwisko autora
#   GET /health          -> tekst OK
#   GET /srodowisko.json -> srodowisko zgodne z serwerem (TEST / PROD)
#   GET /version.json    -> build = numer budowania wdrazanej paczki
# Uzycie: test_portalu.sh <adres, np. http://192.168.56.13> <TEST|PROD> <numer budowania>
set -uo pipefail
ADRES=${1:?adres}; SRODOWISKO=${2:?srodowisko}; BUILD=${3:?numer budowania}
NAZWISKO="Szczerba"
PROBY=6; ODSTEP=5

json() { python3 -c "import json,sys; print(json.load(sys.stdin).get('$1',''))" 2>/dev/null; }

for PROBA in $(seq 1 "$PROBY"); do
  KOD=$(curl -s -o /tmp/portal_strona.$$ -w '%{http_code}' "$ADRES/" || true)
  NAZWISKO_OK=$(grep -qi "$NAZWISKO" /tmp/portal_strona.$$ 2>/dev/null && echo tak || echo nie)
  HEALTH=$(curl -s "$ADRES/health" | tr -d '[:space:]' || true)
  SROD=$(curl -s "$ADRES/srodowisko.json" | json srodowisko)
  WERSJA=$(curl -s "$ADRES/version.json" | json build)
  echo "Proba $PROBA/$PROBY: / = $KOD (nazwisko: $NAZWISKO_OK) | /health = '$HEALTH' | srodowisko = '$SROD' (oczekiwane $SRODOWISKO) | version.json build = '$WERSJA' (oczekiwany $BUILD)"
  if [[ "$KOD" == 200 && "$NAZWISKO_OK" == tak && "$HEALTH" == OK && "$SROD" == "$SRODOWISKO" && "$WERSJA" == "$BUILD" ]]; then
    rm -f /tmp/portal_strona.$$
    echo "TEST OK: $ADRES ($SRODOWISKO) serwuje paczke z budowania #$BUILD"
    exit 0
  fi
  sleep "$ODSTEP"
done
rm -f /tmp/portal_strona.$$
echo "TEST NIEUDANY: $ADRES ($SRODOWISKO) nie spelnia kryteriow po $PROBY probach"
exit 1
