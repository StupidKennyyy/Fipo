# Fipo: varundamine ja ohutu taastetest

Varundatakse finance dokumendid, dev lähtekood, rakenduse seadistus ja anduri logi.
Kui arenduse või rakenduse näidiskaust puudub, luuakse sinna sünteetiline näidis.
Raamatupidamise päriskausta ei lisata testifaili ega taastata selle peale.
Taastetest kasutab juhuslikku proovi, mis pakitakse finantsarhiivi eraldi failina.

Juhtsõlm kogub andmed SSH kaudu, pakib tar.gz arhiivi ning kasutab OpenSSL AES-256-CBC
ja PBKDF2 paroolituletust. Krüptogrammi ja metaandmeid autentib eraldi HMAC-SHA-256;
tavaline SHA-256 kontrollsumma kontrollib ülekannet. Taaste ei dekrüpteeri enne mõlema
kontrollimist. Võtmed hoitakse juhtsõlme püsivas privaatses köites, mitte hoidlas ega
varundusserveris. Vii võtmete eraldi kaitstud varukoopia väljapoole lab'i enne, kui
andmed on päriselt taastamiseks vajalikud. See on õppelabor, mitte tootmise varundus.

Varundusserveris: `/var/lib/fipo-backup/<id>`. Kolm faili iga allika kohta:
`.enc`, `.sha256`, `.json`. Krüpteerimata töökopiad on ainult ajutistes erakaustades.

Kontrollitud kordustest:

```sh
sudo docker compose exec -T hq-controller ansible-playbook playbooks/07_incident_response.yml -e backup_id=<id>
```

Kasuta tegelikku varundus-ID-d ilma nurksulgudeta. Taastatud näidis läheb
`ws-fin-01:/var/tmp/fipo-restore-…` eraldi kataloogi. Salvesta väljundist
taastatud näidise SHA-256, tegelik taastamisaeg ja viieminutilise eesmärgi tulemus.
See test ei ole rünnak ega kirjuta päris raamatupidamise dokumente üle.
