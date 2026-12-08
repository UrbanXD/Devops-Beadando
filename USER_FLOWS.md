# Felhasználói folyamatok

## 1. Vendég konverziója

1. A felhasználó megnyitja a kezdőlapot, és kiválasztja a PDF → DOCX vagy DOCX → PDF irányt.
2. Betallóz egy megfelelő kiterjesztésű, legfeljebb 25 MB-os fájlt.
3. Az API ellenőrzi a fájlt, elvégzi a konverziót, majd visszaküldi az eredményt letöltésre.
4. A fájl nem kerül a felhasználói előzmények közé és nem marad meg a tartós fájltárban.

## 2. Bejelentkezett felhasználó és előzmények

1. A felhasználó regisztrál vagy bejelentkezik.
2. Elvégzi a konverziót; az eredmény letöltése elindul.
3. Az API az előzmény adatait PostgreSQL-ben, a kimeneti fájlt a tartós fájltárban menti.
4. A profiloldalon az előzmény újra letölthető, egyenként törölhető vagy az összes előzmény törölhető.

## 3. Hibás vagy sikertelen konverzió

1. A felhasználó nem megfelelő kiterjesztést választ; a felület hibát jelez és nem indít konverziót. A szerveroldali kiterjesztés-ellenőrzés válasza `415`.
2. Hibás vagy üres dokumentumnál az API `422` választ ad. 25 MB feletti fájlnál az API `413` választ ad.
3. Ha a konverziós program hiányzik, az API `503` választ ad; időtúllépéskor `504` választ ad.
4. A felület megjeleníti a hibaüzenetet. Sikertelen feldolgozásnál nincs letölthető eredmény és nem készül sikeres előzmény.
5. A felhasználó megfelelő fájllal újrapróbálhatja a konverziót, illetve a szolgáltatás helyreállása után ismételheti a műveletet.

## Kapcsolódó automatikus ellenőrzések

Az API-tesztek lefedik a vendégként végzett konverziót, a bejelentkezett konverzió és letöltés folyamatát, valamint az érvénytelen bemenetek és konverziós hibák kezelését. Futtatás: `.venv/bin/python -m pytest backend/tests`.
