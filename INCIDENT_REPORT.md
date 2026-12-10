# Intsidendiraport | täidetakse 4. sprindis

> Tõendid pärinevad enne nimevahetust kontrollitud laborist. Selles Fipo lähtekoodikoopias ei ole uut juurutust ega kordustesti tehtud. Vanad varukoopiad ja võtmed jäid algsesse laborisse.


- Testi kuupäev ja algusaeg:
- Kontrollitud taastamise lõpuaeg:
- Tegelik taastumisaeg:

| Kontrollitav olukord | Andmeallikas ja oodatud alarm | Tegelik tulemus | Taastamise kinnitus |
|---|---|---|---|
| Lubamatu privilegeeritud konto näidisandmetes | Kontode audit | | |
| Kettalt puuduva binaariga protsessi testikirje | Protsesside audit | | |
| Lubamatu kuulava pordi testikirje | Portide audit | | |
| Puuduv näidisfail taastetesti kaustas | Oodatud failide loend | | |

## Tõendid ja järeltegevused

Lisa tegelikud ajatemplid, seire väljund ja taastatud näidisfaili kontrollsumma. Ära märgi kontrolli läbituks enne, kui oled tulemuse mõõtnud.

<!-- FIPO:RESTORE:BEGIN -->
## Kaitsev taastetest (tegelik mõõtmine)

- Varukoopia ID: `20261210T172826Z-49db1f26`. Allikad: finance, developer, server, sensor.
- Kontrollitud taastamisaeg: **1,35 sekundit**; viie minuti eesmärk täidetud.
- Taastatud näidise SHA-256: `6aee4db765d2f288ca9c1212604d3008013b2aaf093fbeab685c11d2d27a2b53`. Kontrolliti nii SHA-256 kui HMAC-i.
- Taastatud ainult sünteetiline testifail eraldi `ws-fin-01:/var/tmp/` kataloogi. Päriskataloogi sisu ei kirjutatud üle.

## Hoiatuste harjutus

Kontrollitud sünteetilisi hoiatusevälju: **4/4**. Sisend oli märgistatud testandmestik; ühtegi ründeskripti ei käivitatud, päris turvaaruannet ei muudetud. See kontrollib kuvatamist, mitte päris sissetungi detektori tundlikkust.

Vaata [kontrolltulemusi](DEFENSE_EVIDENCE.md).
<!-- FIPO:RESTORE:END -->
