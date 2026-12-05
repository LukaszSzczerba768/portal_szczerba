// Monitoring platformy produkcyjnej SzczerbaNet (zadanie Jenkins: monitoring_szczerba) - potok SKRYPTOWY.
//
// Uruchamiany cyklicznie co 15 minut. Zamknieta lista sprawdzen (opis projektu, Czesc 2 pkt 4):
//   1. portal PROD: GET http://www.szczerba.lan/        -> kod 200
//   2. portal PROD: GET http://www.szczerba.lan/health  -> tekst OK
//   3. serwer DNS (BIND) na PROD: A www.szczerba.lan     -> adres PROD
//   4. produkcyjny AdGuard Home: A www.szczerba.lan      -> adres PROD (AdGuard Home -> BIND PROD)
//   dodatkowo: portal PROD po adresie IP (odroznia awarie portalu od awarii rozwiazywania nazw).
// Nazwa www.szczerba.lan jest rozwiazywana przez DNS agenta (AGENT: pierwszy DNS = AdGuard Home).
// Kazde nieudane sprawdzenie trafia do wiadomosci z alarmem; przebieg konczy sie wtedy bledem.

properties([
  pipelineTriggers([cron('H/15 * * * *')]),
  disableConcurrentBuilds(),
  buildDiscarder(logRotator(numToKeepStr: '300'))
])

def NAZWA_PORTALU = 'www.szczerba.lan'
def IP_PROD = '192.168.56.14'
def IP_AGH = '192.168.56.15'

// nazwa sprawdzenia -> true/false (kolejnosc zachowana)
def wyniki = [:]

// sprawdzenie = polecenie powloki; kod 0 oznacza sukces; 3 proby co 5 s (chwilowe zaklocenia)
def sprawdz = { String nazwa, String polecenie ->
  def rc = sh(returnStatus: true, script: """
    for proba in 1 2 3; do
      if ${polecenie}; then exit 0; fi
      echo "proba \$proba nieudana"; sleep 5
    done
    exit 1
  """)
  wyniki[nazwa] = (rc == 0)
  echo "${rc == 0 ? 'OK   ' : 'BLAD '} ${nazwa}"
}

node('agent_szczerba') {
  timestamps {
    stage('Portal PROD') {
      sprawdz("portal PROD: GET http://${NAZWA_PORTALU}/ -> 200",
        "[ \"\$(curl -s -m 10 -o /dev/null -w '%{http_code}' http://${NAZWA_PORTALU}/)\" = 200 ]")
      sprawdz("portal PROD: GET http://${NAZWA_PORTALU}/health -> OK",
        "curl -s -m 10 http://${NAZWA_PORTALU}/health | grep -qx 'OK'")
      sprawdz("portal PROD po adresie IP: GET http://${IP_PROD}/health -> OK (dodatkowe)",
        "curl -s -m 10 http://${IP_PROD}/health | grep -qx 'OK'")
    }
    stage('DNS BIND PROD') {
      sprawdz("BIND PROD (${IP_PROD}): A ${NAZWA_PORTALU} -> ${IP_PROD}",
        "[ \"\$(dig @${IP_PROD} ${NAZWA_PORTALU} A +short +time=3 +tries=1)\" = ${IP_PROD} ]")
    }
    stage('AdGuard Home PROD') {
      sprawdz("AdGuard Home PROD (${IP_AGH}): A ${NAZWA_PORTALU} -> ${IP_PROD}",
        "[ \"\$(dig @${IP_AGH} ${NAZWA_PORTALU} A +short +time=3 +tries=1)\" = ${IP_PROD} ]")
    }
    stage('Wynik') {
      def nieudane = []
      def lista = ''
      for (nazwa in wyniki.keySet()) {
        if (!wyniki[nazwa]) { nieudane << nazwa }
        lista += (wyniki[nazwa] ? ' [OK]   ' : ' [BLAD] ') + nazwa + '\n'
      }
      echo "Sprawdzenia: ${wyniki.size()}, nieudane: ${nieudane.size()}"
      if (nieudane) {
        def listaNieudanych = ''
        for (n in nieudane) { listaNieudanych += ' - ' + n + '\n' }
        currentBuild.result = 'FAILURE'
        emailext(
          to: '$DEFAULT_RECIPIENTS',
          subject: "ALARM monitoring_szczerba #${env.BUILD_NUMBER}: ${nieudane.size()} nieudane sprawdzenie(a) platformy PROD",
          body: """Monitoring platformy produkcyjnej SzczerbaNet wykryl problem.

Nieudane sprawdzenia:
${listaNieudanych}
Wszystkie sprawdzenia:
${lista}

Zadanie: ${env.JOB_NAME} #${env.BUILD_NUMBER}
Logi: ${env.BUILD_URL}console
"""
        )
        error("Nieudane sprawdzenia: ${nieudane.join('; ')}")
      }
    }
  }
}
