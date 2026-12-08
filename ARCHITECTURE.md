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

## CI és GitOps kiadás

```mermaid
flowchart LR
    Main[main ág] --> CI[CI: teszt, build, biztonsági kapu]
    CI --> Artifact[Átvizsgált image artifact]
    Artifact --> GHCR[GHCR: commit tag és digest]
    GHCR --> PR[Fejlesztői promotion PR]
    PR -->|review és merge| DevValues[Development values Gitben]
    DevValues --> ArgoDev[Argo CD development Application]
    ArgoDev --> Dev[Development namespace]
    DevValues -->|azonos digest, külön promotion PR| StagingValues[Staging values Gitben]
    StagingValues --> ArgoStage[Argo CD staging Application]
    ArgoStage --> Staging[Staging namespace]
```

A CI az image artifactet egyszer építi és ellenőrzi; a publikálás ezt az artifactet használja újra. A klaszter image-enként registry digestet kap, így a tag újrapublikálása nem változtatja meg a már jóváhagyott telepítést. A development automatikus promotion PR-t kap, stagingre a kipróbált digest külön, review-zott PR-rel vihető tovább. Az Argo CD a Gitben tárolt Helm chartot rendereli és az élő állapotot egyezteti; a GitOps namespace-ekben a Helm CLI nem kezelheti ugyanazokat az erőforrásokat.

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
- A fejlesztői környezet Docker Compose-t, a Kubernetes kézi telepítése Helm chartot, a GitOps telepítése Argo CD által renderelt Helm chartot használ. Külön namespace-ek és értékfájlok választják el a két kezelési módot.
- A GitHub Actions csak sikeres teszt, image-vizsgálat, SBOM-aláírás és security gate után publikál image-et GHCR-be. A deployment Gitben review-zott értékváltozáson keresztül jut el a klaszterhez; a CI nem rendelkezik Kubernetes-hozzáféréssel.

## Hitelesítési adatok

A helyi beállítások a `.env` fájlból származnak, amely nincs a Gitben. Kubernetesben a futási értékeket a `converter-runtime` Secret tárolja. Valódi hozzáférési adat nem kerül a forráskódba.
