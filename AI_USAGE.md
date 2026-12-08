# AI-használat

## Felhasználás

A projekt követelményeit, funkcióit és technológiai döntéseit én határoztam meg. AI-t célzott segítségként használtam egyes kódmódosítások megtervezéséhez, hibakimenetek értelmezéséhez és dokumentációs szövegek pontosításához. A javaslatok közül én választottam ki, melyiket építem be.

## Ellenőrzés

- Minden AI által generált módosítást a diff alapján átnéztem.
- A backend teszteket, frontend buildet és helyi szolgáltatásokat én futtattam vagy ellenőriztem.
- Sikertelen ellenőrzés után a kapott kimenetből indultam ki, majd javítottam, amit kellet ha el akadtam akkor az AI-al konzultátltam, majd újra ellenőriztem a javaslatait és az alapján folytattam.
- A végső elfogadásról és a projekt állapotáról én döntöttem; az AI javaslata önmagában nem számított bizonyítéknak.

## Példák

- Egy konverziós előzménytörlési teszt nem a várt fájltartalmat kapta vissza. Megosztottam a teszteredményt, áttekintettem a javítási javaslatot, majd újrafuttattam a teszteket; mind sikeres lett.
- A Prometheus nem érte el az API-t, mert a healthcheck nem vált egészséges állapotúvá. Áttekintettem a hibaüzenetek alapján készült konfigurációs javaslatot, majd Compose-ban ellenőriztem a targetet, a dashboard frissülését és a riasztás megjelenését.

Éles hozzáférési adatot nem használtam AI-promptban. A kód- és konfigurációs javaslatokat a projekt követelményeihez igazítottam, és az ellenőrzési eredmény alapján fogadtam el vagy módosítottam.
