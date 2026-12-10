# Võrguarhitektuur

> Tõendid pärinevad enne nimevahetust kontrollitud laborist. Selles Fipo lähtekoodikoopias ei ole uut juurutust ega kordustesti tehtud. Vanad varukoopiad ja võtmed jäid algsesse laborisse.


| Seade | Baaskujutis | Tsoon ja IP | Roll |
|---|---|---|---|
| hq-controller | Ubuntu 24.04 | mgmt_net 172.30.10.10, corp_net 172.30.20.10, dmz_iot 172.30.30.10 | Ansible'i juhtsõlm |
| backup-vault | Debian 12 | mgmt_net 172.30.10.20 | Varunduse siht |
| ws-dev-01 | Ubuntu 24.04 | corp_net 172.30.20.21 | Arendaja |
| ws-fin-01 | Ubuntu 24.04 | corp_net 172.30.20.22 | Raamatupidaja |
| srv-app-01 | Rocky Linux 9 | corp_net 172.30.20.23 | Rakenduseserver |
| kiosk-lobby | Debian 12 | dmz_iot 172.30.30.31 | Kiosk |
| iot-sensor-1 | Alpine Linux | dmz_iot 172.30.30.32 | Andur, kirjutab minutiti logi |
| iot-cam-1 | Debian 12 Slim | dmz_iot 172.30.30.33 | Kaamera simulaator |

Kõik tsoonid on omaette /24 Docker bridge-võrgud ja seatud `internal: true`. Ainult juhtsõlm kuulub kõigisse tsoonidesse; IP-pakettide edasisuunamine sellel on välja lülitatud. Juhtsõlm algatab SSH-ühendused ise. Sama tsooni liikmed võivad üksteisega suhelda; tsoonide eraldatus ei ole sama mis iga seadme täielik eraldamine. [Docker Compose'i võrgud](https://docs.docker.com/compose/how-tos/networking/).

- Ed25519 võtmepaar tekib esimesel käivitusel juhtsõlmes. Privaatvõtme köide on ainult seal; sihtseadmed loevad üksnes avalikku võtit.
- Sihtsõlmedes pole avaldatud hostiporte. SSH lubab ainult `fleet` kontot ja avaliku võtmega autentimist, mitte root-kontot ega paroole.
- `fleet` saab konteineris halduseks sudo kaudu õigusi tõsta. See ei ole kioski ega raamatupidaja lõppkasutajakonto. Labi puhul usaldatakse SSH serveri võtit esimesel ühendusel; pärast seda tuvastatakse võtme ootamatu muutus.
- Docker host ja Dockerile administraatoriõigustega ligipääs jäävad usalduspiirist välja. Konteinerid jagavad hosti Linuxi tuuma, kuigi kasutajaruumid on eri distributsioonidest.
- Kõik seadmed on simulatsioonid. Ära lisa laborisse päris finantsfaile, võtmeid ega teiste süsteemide mandaate.
- Käitusaegne paketihoidlate ligipääs ei ole vaikimisi lubatud; järgmises sprindis tuleb paketid lisada image'i ehitamise ajal või jaotada kontrollitud viisil juhtsõlmest.

<!-- FIPO:LIVE-ARCH:BEGIN -->
## Töötava labori tegelik võrgukaart

Järgmised aadressid on loetud töötavatest konteineritest. Need on ülimuslikud varasema näidisplaani suhtes.

| Võrk | Alamvõrk | Ligipääs |
|---|---|---|
| `fipo_corp_net` | `10.221.20.0/24` | sisemine |
| `fipo_dashboard_ingress` | `172.18.0.0/16` | hosti ligipääs |
| `fipo_dmz_iot` | `10.221.30.0/24` | sisemine |
| `fipo_mgmt_net` | `172.30.10.0/24` | sisemine |

| Seade | Roll | Võrgud ja aadressid |
|---|---|---|
| `hq-controller` | Ansible, Nginx ja turvaseire | `fipo_corp_net: 10.221.20.10`, `fipo_dashboard_ingress: 172.18.0.2`, `fipo_dmz_iot: 10.221.30.10`, `fipo_mgmt_net: 172.30.10.10` |
| `backup-vault` | krüpteeritud varundus | `fipo_mgmt_net: 172.30.10.20` |
| `ws-dev-01` | arendaja tööjaam | `fipo_corp_net: 10.221.20.21` |
| `ws-fin-01` | raamatupidaja tööjaam | `fipo_corp_net: 10.221.20.22` |
| `srv-app-01` | Rocky rakenduseserver | `fipo_corp_net: 10.221.20.23` |
| `kiosk-lobby` | piiratud infokiosk | `fipo_dmz_iot: 10.221.30.31` |
| `iot-sensor-1` | Alpine andur | `fipo_dmz_iot: 10.221.30.32` |
| `iot-cam-1` | kaamera simulaator | `fipo_dmz_iot: 10.221.30.33` |

Kolm seadmetsooni on sisemised. Dashboardi lisavõrk teenindab ainult juhtsõlme; hosti port on seotud loopback-aadressiga.
<!-- FIPO:LIVE-ARCH:END -->
