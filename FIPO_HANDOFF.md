# Fipo 2026: üleandmine

See on lähtekoodikoopia. Eelmine töötav labor, selle krüpteeritud varukoopiad,
võtmed ja paigaldatud konteinerid jäid muutmata. Ära käivita koopiat samal
Docker daemonil vana labori kõrval: konteinerinimed, alamvõrgud ja port 8080
on samad. Uus juurutus tuleb eraldi Docker hostile või alles pärast kavandatud
migratsiooni ja varukoopiate kontrollimist.

Repo ei sisalda allalaaditud Osquery pakette. Uuel juurutusel laadi ametliku
[Osquery 5.24.1 väljalaske](https://github.com/osquery/osquery/releases/expanded_assets/5.24.1)
amd64 DEB ja x86_64 RPM projekti kausta `artifacts/` ning kontrolli tegija avaldatud SHA-256.
Seejärel, pärast `docker compose up --build -d --wait` käivitamist, rakenda järjekorras
`01_deploy_agents.yml`, `03_profiles.yml`, `04_hardening.yml` ja `02_generate_cmdb.yml`.
Käivita `05_security_audit.yml -e record_baseline=true` ainult puhtal laboril.
Uus varundus ja sünteetiline taastetest: `06_fleet_backup.yml -e rehearse_restore=true`.

Hoidlasse sobivad konfiguratsioon ja dokumentatsioon, mitte allalaaditud paketid,
varukoopiad ega võtmed. Enne GitHubi üleslaadimist vaata staged failid üle.
