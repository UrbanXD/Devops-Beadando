# Architektúra

## Rendszerfelépítés

```mermaid
flowchart LR
    User[Felhasználó böngészője] --> Web[React és TypeScript]
    Web -->|/api kérések| API[FastAPI]
    API --> DB[(PostgreSQL)]
    API -->|bejelentkezett eredmények| Files[(Tartós fájltár)]
    API --> PDFDOCX[pdf2docx<br/>PDF -> DOCX]
    API --> DOCXPDF[LibreOffice<br/>DOCX -> PDF]
    Prometheus -->|/metrics/ scrape| API
    Grafana --> Prometheus
```

Fejlesztéskor a Vite továbbítja az API-kéréseket. A konténeres webkiszolgáló Nginx szolgálja ki a React felületet, és továbbítja az `/api/` útvonalakat a FastAPI-nak.

## Adattárolás

- A PostgreSQL tárolja a felhasználókat, refresh sessionöket és a bejelentkezett felhasználók konverziós előzményeit.
- A konvertált fájlok a `STORAGE_PATH` könyvtárba kerülnek. Docker Compose esetén ezt a `converter-data` volume, Kubernetesben PVC tartja meg.
- A vendégként végzett konverzió eredménye közvetlenül letöltődik, előzmény és tartós fájl nem készül róla.

## Fontos döntések

- A React/TypeScript felület és a FastAPI API külön komponens. A konverziót az API végzi és ellenőrzi.
- A PDF → DOCX feldolgozást a `pdf2docx`, a DOCX → PDF feldolgozást a konténerben futó LibreOffice végzi.
- Az előzmények adatbázisban, a fájltartalmak külön fájltárban vannak. Így az adatbázis nem tárol dokumentumbinárisokat.
- A vendégkonverzió nem igényel fiókot. Tartós előzmény csak bejelentkezett felhasználónál készül.
- A helyi Prometheus és Grafana az `observability` Compose-profillal indul. Az alkalmazás JSON naplókat a konténer szabványos kimenetére ír.
- A fejlesztői környezet Docker Compose-t, a Kubernetes fejlesztői és staging telepítése Helm chartot használ. A környezeti értékek külön fájlban vannak.

## Hitelesítési adatok

A helyi beállítások a `.env` fájlból származnak, amely nincs a Gitben. Kubernetesben a futási értékeket a `converter-runtime` Secret tárolja. Valódi hozzáférési adat nem kerül a forráskódba.
