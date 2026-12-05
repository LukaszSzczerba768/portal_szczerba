// Potok portalu SzczerbaNet (zadanie Jenkins: portal_szczerba) - potok deklaratywny.
//
//   SRODOWISKO=TEST (Poll SCM lub recznie): skan sekretow (gitleaks) -> walidacja -> paczka (strona + version.json + pliki Ansible)
//                   -> wdrozenie na TEST (wtyczka Ansible) -> test -> archiwizacja paczki (tylko po udanym tescie)
//   SRODOWISKO=PROD (wylacznie recznie, WERSJA = numer budowania): pobranie paczki z tego budowania
//                   (Copy Artifact) -> zatwierdzenie (input) -> wdrozenie tej samej paczki na PROD -> test
//   Wycofanie zmian: SRODOWISKO=PROD z wczesniejszym numerem budowania.
pipeline {
  agent { label 'agent_szczerba' }

  options {
    // jedno wdrozenie naraz (TEST i PROD korzystaja z tego samego zadania)
    disableConcurrentBuilds()
    // pozwolenie na kopiowanie paczek z budowan tego zadania przy promocji na PROD
    copyArtifactPermission('portal_szczerba')
    // paczki starszych budowan zostaja - sa potrzebne do wycofania zmian
    buildDiscarder(logRotator(numToKeepStr: '50', artifactNumToKeepStr: '50'))
    timestamps()
  }

  parameters {
    choice(name: 'SRODOWISKO', choices: ['TEST', 'PROD'],
           description: 'TEST - nowa paczka z galezi main i wdrozenie na TEST; PROD - promocja paczki wskazanej w WERSJA')
    string(name: 'WERSJA', defaultValue: '',
           description: 'Tylko dla PROD: numer budowania, ktorego paczka (po udanym tescie na TEST) ma trafic na PROD')
  }

  // sprawdzanie galezi main co ok. 2 minuty; budowanie z wyzwalacza = sciezka TEST (wartosci domyslne)
  triggers { pollSCM('H/2 * * * *') }

  environment {
    ADRES_TEST = 'http://192.168.56.13'
    ADRES_PROD = 'http://192.168.56.14'
    ANSIBLE_FORCE_COLOR = 'false'
  }

  stages {
    // ------------------------------------------------------------- sciezka TEST
    stage('Skan sekretow') {
      when { expression { params.SRODOWISKO == 'TEST' } }
      steps {
        // gitleaks (/usr/local/bin na agencie) - cala historia repozytorium, wartosci w raporcie zamaskowane;
        // znaleziony sekret przerywa potok, zanim paczka powstanie i trafi na serwer
        sh 'gitleaks version && gitleaks git --redact --verbose --exit-code 1 .'
      }
    }

    stage('Walidacja') {
      when { expression { params.SRODOWISKO == 'TEST' } }
      steps {
        sh 'ansible-playbook --syntax-check -i inventory.yml wdrozenie_portalu.yml'
        sh 'ansible-lint wdrozenie_portalu.yml'
      }
    }

    stage('Paczka') {
      when { expression { params.SRODOWISKO == 'TEST' } }
      steps {
        script {
          env.KOMMIT = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
          env.PACZKA = "portal-${env.BUILD_NUMBER}.tar.gz"
        }
        // version.json: numer budowania, commit, data - bez nazwy srodowiska (paczka identyczna na TEST i PROD)
        sh '''
          printf '{\n  "build": "%s",\n  "commit": "%s",\n  "data": "%s"\n}\n' \
            "$BUILD_NUMBER" "$KOMMIT" "$(date --iso-8601=seconds)" > strona/version.json
          cat strona/version.json
          rm -rf paczka && mkdir paczka
          cp -r strona zadania wdrozenie_portalu.yml inventory.yml ansible.cfg requirements.yml paczka/
          tar czf "$PACZKA" -C paczka .
          tar tzf "$PACZKA" | sort
        '''
      }
    }

    stage('Wdrozenie TEST') {
      when { expression { params.SRODOWISKO == 'TEST' } }
      steps {
        dir('paczka') {
          ansiblePlaybook(playbook: 'wdrozenie_portalu.yml', inventory: 'inventory.yml', limit: 'test',
                          credentialsId: 'deploy-ssh', disableHostKeyChecking: true, colorized: false)
        }
      }
    }

    stage('Test TEST') {
      when { expression { params.SRODOWISKO == 'TEST' } }
      steps {
        sh 'bash testy/test_portalu.sh "$ADRES_TEST" TEST "$BUILD_NUMBER"'
      }
    }

    stage('Archiwizacja paczki') {
      when { expression { params.SRODOWISKO == 'TEST' } }
      steps {
        // tylko budowania, ktore przeszly test na TEST, maja paczke - tylko one moga trafic na PROD
        archiveArtifacts(artifacts: "${env.PACZKA}", fingerprint: true, onlyIfSuccessful: true)
      }
    }

    // ------------------------------------------------------------- sciezka PROD
    stage('Pobranie paczki') {
      when { expression { params.SRODOWISKO == 'PROD' } }
      steps {
        script {
          if (!(params.WERSJA ==~ /\d+/)) {
            error("Promocja na PROD wymaga parametru WERSJA (numer budowania), podano: '${params.WERSJA}'")
          }
        }
        // brak paczki (budowanie nieudane lub nieistniejace) przerywa potok
        copyArtifacts(projectName: env.JOB_NAME, selector: specific(params.WERSJA),
                      filter: 'portal-*.tar.gz', target: 'promocja', fingerprintArtifacts: true)
        // numer wersji wprost z parametru potoku (nie ze zmiennej srodowiskowej powloki)
        sh """
          rm -rf promocja/paczka && mkdir promocja/paczka
          tar xzf 'promocja/portal-${params.WERSJA}.tar.gz' -C promocja/paczka
          cat promocja/paczka/strona/version.json
        """
        script {
          def v = readJSON(file: 'promocja/paczka/strona/version.json')
          if (v.build != params.WERSJA) {
            error("Paczka zawiera build ${v.build}, a oczekiwano ${params.WERSJA}")
          }
          env.PROMOWANY_KOMMIT = v.commit
          env.PROMOWANA_DATA = v.data
        }
      }
    }

    stage('Zatwierdzenie PROD') {
      when { expression { params.SRODOWISKO == 'PROD' } }
      steps {
        input(message: "Wdrozyc na PROD paczke z budowania #${params.WERSJA} (commit ${env.PROMOWANY_KOMMIT}, zbudowana ${env.PROMOWANA_DATA})?",
              ok: 'Wdrazaj na PROD')
      }
    }

    stage('Wdrozenie PROD') {
      when { expression { params.SRODOWISKO == 'PROD' } }
      steps {
        dir('promocja/paczka') {
          ansiblePlaybook(playbook: 'wdrozenie_portalu.yml', inventory: 'inventory.yml', limit: 'prod',
                          credentialsId: 'deploy-ssh', disableHostKeyChecking: true, colorized: false)
        }
      }
    }

    stage('Test PROD') {
      when { expression { params.SRODOWISKO == 'PROD' } }
      steps {
        sh "bash testy/test_portalu.sh \"\$ADRES_PROD\" PROD '${params.WERSJA}'"
      }
    }
  }

  post {
    failure {
      // adresat: domyslni odbiorcy z konfiguracji Jenkins (email-ext), bez adresu w repozytorium
      emailext(
        to: '$DEFAULT_RECIPIENTS',
        subject: "Jenkins: NIEUDANE budowanie ${env.JOB_NAME} #${env.BUILD_NUMBER} (${params.SRODOWISKO})",
        body: """Zadanie: ${env.JOB_NAME}
Numer budowania: ${env.BUILD_NUMBER}
Srodowisko: ${params.SRODOWISKO}${params.SRODOWISKO == 'PROD' ? ', promowana paczka z budowania #' + params.WERSJA : ''}
Wynik: ${currentBuild.currentResult}
Logi: ${env.BUILD_URL}console
"""
      )
    }
    always {
      cleanWs(deleteDirs: true, notFailBuild: true)
    }
  }
}
