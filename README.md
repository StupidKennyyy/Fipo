# Fipo 2026

Fipo on kliendiseadmete halduse lõpuprojekt. Docker Compose käivitab kaheksa Linuxi konteinerit, mis esindavad ettevõtte seadmeparki. Ansible haldab neid ühest juhtsõlmest. Osquery ja Alpini telemeetriaskript annavad ülevaate seadmetest; turvaseire ja krüpteeritud varundus aitavad kontrollida, kas muudatused avastatakse ja andmed saab taastada.

## Mida projektis teha?

| Etapp | Ülesanne | Mida kaitsmisel näidata |
|---|---|---|
| 1. Taristu | Ehita kolm sisemist võrgutsooni ning seadista SSH-võtmed ja Ansible. | Kaheksa töötavat konteinerit, seitse Ansible'i `pong` vastust ja tõend, et IoT-tsoon ei pääse otse finantstööjaama ega varundusserverisse. |
| 2. Inventar ja profiilid | Kogu Osquery ja Alpini skriptiga telemeetriat. Loo arendaja, raamatupidaja ja kioski profiil. | CMDB-s on kaheksa rida. Näita tarkvarapakette ja porte, finantskausta õigusi ning kioski piiratud kesta. |
| 3. Karastamine ja varundus | Piira SSH võtmega sisselogimisele, kontrolli kriitiliste failide terviklust ja varunda neli andmeallikat. | Turvaseire leht, 10-minutilise karastamise logi ja neli krüpteeritud varukoopiat koos SHA-256 kontrollsummadega. |
| 4. Taaste ja dokumentatsioon | Tee eraldatud sünteetilise failiga taastetest, mõõda aega ja dokumenteeri tulemus. | Taastatud faili kontrollsumma, tegelik taastamisaeg, võrguskeem ja intsidendiraport. Siht on alla viie minuti. |

### Seadmed ja võrgud

| Tsoon | Seadmed | Roll |
|---|---|---|
| `mgmt_net` | `hq-controller`, `backup-vault` | Keskhaldus, CMDB, turvaseire ja varundus |
| `corp_net` | `ws-dev-01`, `ws-fin-01`, `srv-app-01` | Arendus, finants ja rakendusserver |
| `dmz_iot` | `kiosk-lobby`, `iot-sensor-1`, `iot-cam-1` | Kiosk, andur ja kaamera simulaator |

Juhtsõlm on ühendatud kõigi kolme tsooniga. Ainult juhtsõlm kasutab ka juhtpaneeli avaldamiseks lisavõrku `dashboard_ingress`. Veeb on hostis seotud aadressiga `127.0.0.1:8080`; seadmete SSH porte ei avaldata hosti kaudu. Tegelik IP-plaan on failides [ARCHITECTURE.md](ARCHITECTURE.md), `docker-compose.yml` ja `hosts.ini`. Konteinerid jagavad hosti Linuxi tuuma.

## Esmane juurutamine

Vaja on **Linuxi x86-64 Docker Engine'it, Docker Compose v2 ja internetiühendust Docker-kujutiste ning Osquery pakettide allalaadimiseks**. Allolevad käsud eeldavad, et Docker vajab selles masinas `sudo`-t; kui saad Dockerit juba ilma `sudo`-ta kasutada, jäta see ära.

Laadi GitHubist alla projekti lähtekood või klooni repo. Paki ZIP lahti ja ava terminal kaustas, kus asuvad **mõlemad Compose'i failid** ja `hosts.ini`. Kasuta esmatestiks eraldi Docker Engine'it, kui samas masinas juba töötab Fipo või varasem samade konteinerinimedega labor. Teisest kaustast käivitamine ei eralda sama Compose'i projektinimega laboreid.

### 1. Käivita konteinerid ja kontrolli SSH-d

```sh
sudo docker compose config -q &&
sudo docker compose up --build -d --wait &&
sudo docker compose ps &&
sudo docker compose exec -T hq-controller ansible managed -m ansible.builtin.ping
```

Oota kaheksat töötavat konteinerit ja **seitset `pong` vastust**. Ansible'i `ping` testib SSH-ühendust ja Pythonit, mitte ICMP-d. Kui see samm ei õnnestu, ära jätka. [Docker Compose'i käivitamisjuhend](https://docs.docker.com/reference/cli/docker/compose/up/) · [Ansible'i ping-moodul](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/ping_module.html)

### 2. Pane Osquery paketid kausta `artifacts/`

Laadi [Osquery 5.24.1 ametlikust väljalaskest](https://github.com/osquery/osquery/releases/expanded_assets/5.24.1) alla need kaks faili ja tõsta need projekti juurkausta alla **`artifacts/`**. Kui kausta pole, loo see. Neid pakette ei panda GitHubi.

| Fail | Kasutus |
|---|---|
| `osquery_5.24.1-1.linux_amd64.deb` | Ubuntu ja Debian |
| `osquery-5.24.1-1.linux.x86_64.rpm` | Rocky Linux |

Kontrolli failide SHA-256 summasid enne paigaldamist:

```sh
printf '%s\n' \
  'c6a37aec1156712cce0fafeb01a3697a2b73a1863a2b39fc3473b07600aea68d  artifacts/osquery_5.24.1-1.linux_amd64.deb' \
  'e0ba6a45327a5abdfa42b4ae9f37637af5c4006d588061940668358f80d59244  artifacts/osquery-5.24.1-1.linux.x86_64.rpm' |
  sha256sum -c -
```

Mõlemad peavad andma `OK`. Juhtsõlm kopeerib paketid sihtseadmetesse, nii et sisemised seadmevõrgud ei vaja internetti. Alpine kasutab Osquery asemel kohalikku telemeetriaskripti.

### 3. Rakenda profiilid, karasta seadmed ja loo veebilehed

```sh
sudo docker compose exec -T hq-controller ansible-playbook playbooks/01_deploy_agents.yml &&
sudo docker compose exec -T hq-controller ansible-playbook playbooks/03_profiles.yml &&
sudo docker compose exec -T hq-controller flock -w 120 /run/fipo-hardening.lock ansible-playbook playbooks/04_hardening.yml &&
sudo docker compose exec -T hq-controller flock -w 120 /run/fipo-cmdb.lock ansible-playbook playbooks/02_generate_cmdb.yml &&
sudo docker compose exec -T hq-controller flock -w 120 /run/fipo-audit.lock ansible-playbook playbooks/05_security_audit.yml -e record_baseline=true
```

Loo turvaseire algtase ainult teadaolevalt puhtas laboris. Playbook ei kirjuta olemasolevat algtaset üle. Kui mõni fail hiljem muutub, selgita enne uue algtaseme salvestamist välja põhjus.

Ava brauser **samal masinal, kus Docker töötab**:

- **CMDB:** `http://127.0.0.1:8080/` — oota kaheksat seadmerida.
- **Turvaseire:** `http://127.0.0.1:8080/security.html` — ava pärast auditit; see leht tekib CMDB-st eraldi.

Port 8080 võib olla avaldatud juba enne lehe loomist. Kui saad `404`, vaata, kas vastav playbook lõppes edukalt. Kui ühendus katkeb enne HTTP vastust, vaata juhtsõlme logi käsuga `sudo docker compose logs --tail=30 hq-controller`.

### 4. Tee varukoopia ja ohutu taastetest

Kasuta ainult õppelabori andmeid kuna see ei ole tegelikult üles hoidev masin. Varundatakse finantskaust, arendaja lähtekood, rakenduse seadistus ja anduri logi. Taastetest kasutab sünteetilist faili ega kirjuta finantskausta üle.

```sh
sudo docker compose exec -T hq-controller ansible-playbook playbooks/06_fleet_backup.yml -e rehearse_restore=true
```

Oota **nelja `BACKED UP` rida**, kinnitust SHA-256 ja HMAC-i kohta ning rida **`RESTORE TIME`**. Salvesta enda juurutuse tegelik tulemus. Varem mõõdetud **1,35 sekundit** pärineb algsest laborist, mitte Fipo värskest varundushoidlast. Vaata [BACKUP.md](BACKUP.md) ja [INCIDENT_REPORT.md](INCIDENT_REPORT.md).

## Peatamine ja GitHubi üleandmine

- **Peata konteinerid andmeid eemaldamata:** `sudo docker compose stop`. Jätkamiseks kasuta `sudo docker compose start`. `down` eemaldab konteinerid ja nende kirjutuskihi; ära kasuta `down -v`, kui tahad säilitada võtmeid ja varukoopiaid.
- **Hoidlasse lähevad** Compose'i failid, Ansible'i inventar ja playbook'id, `docker/`, `profiles/`, `scripts/` ja dokumentatsioon. Säilita eelkõige `docker/fipo-nginx.conf` ja `docker/fipo-cmdb.cron`.
- **Hoidlasse ei lähe** `artifacts/`, allalaaditud paketid, võtmed, paroolifailid, varukoopiad ega pärisandmed. Ühekordsed parandusinstallerid pole värskeks juurutuseks vajalikud.
- **Kaitsmise tõendid:** [DEFENSE_EVIDENCE.md](DEFENSE_EVIDENCE.md) ja [INCIDENT_REPORT.md](INCIDENT_REPORT.md). Hoia sünteetilised hoiatused, päris käitustestid ja varasema juurutuse tulemused selgelt eraldi.
