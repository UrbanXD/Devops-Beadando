# Beadási bizonyítékok

Ez a dokumentum a projekt ellenőrzéseinek és üzemeltetési próbáinak eredményét foglalja össze. A részletes visszaállítási próba a [DEPLOYMENT.md](DEPLOYMENT.md), a megfigyelhetőség leírása és a kézi riasztáspróba az [OBSERVABILITY.md](OBSERVABILITY.md) fájlban található.

## Automatizált ellenőrzések és biztonság

- A GitOps pull request #6 ellenőrzési oldalán 19 sikeres és 3 kihagyott check látszott. A kihagyott checkek a workflow esemény- és feltételbeállításai miatt maradtak ki. [PR #6 checks](https://github.com/UrbanXD/Devops-Beadando/pull/6/checks)
- A `main` ágra merge-elt `8dcc766b94845a0b5c3940a083ea653711318f54` commit után a CI automatikusan létrehozta a fejlesztői image promotion PR-t. Ez igazolja, hogy a jóváhagyott image-ek GHCR-publikálása és a promotion folyamat elindult. [PR #7](https://github.com/UrbanXD/Devops-Beadando/pull/7)
- A CI jobok naplói és letölthető artifactjei: [GitHub Actions](https://github.com/UrbanXD/Devops-Beadando/actions).
- A CI futások vizsgálati jelentései, SBOM-jai és aláírási bundle-jei a kapcsolódó GitHub Actions futás artifactjei között érhetők el. A nagy méretű, generált JSON jelentések nincsenek a Gitben tárolva.
- A `main` ág védelme a GitHub repository beállításaiban van bekapcsolva.

## Felhasználói folyamatok és automatikus tesztek

A három dokumentált folyamat — vendég konverziója, bejelentkezett felhasználó és előzmények, valamint hibás vagy sikertelen konverzió — a [USER_FLOWS.md](USER_FLOWS.md) fájlban olvasható. Az API-tesztek ezeket a sikeres és hibás eseteket ellenőrzik; helyi futtatásuk: `.venv/bin/python -m pytest backend/tests`. A CI teszteredményei a [PR #6 ellenőrzésein](https://github.com/UrbanXD/Devops-Beadando/pull/6/checks) és a [GitHub Actions futásoknál](https://github.com/UrbanXD/Devops-Beadando/actions) láthatók.

## GitOps állapot

2026-12-09-i ellenőrzés a `kind-converter` klaszteren:

| Környezet | Argo CD alkalmazás | Sync | Health | API / web / DB | PVC-k |
|---|---|---|---|---|---|
| Development | `converter-gitops-development` | `Synced` | `Healthy` | mind `1/1`, podok `Running` | `api-data` és `postgres-data-db-0`: `Bound` |
| Staging | `converter-gitops-staging` | `Synced` | `Healthy` | mind `1/1`, podok `Running` | `api-data` és `postgres-data-db-0`: `Bound` |

Ellenőrző parancsok:

```sh
kubectl --context kind-converter -n argocd get applications
kubectl --context kind-converter -n converter-gitops-dev get deployments,statefulsets,pods,pvc
kubectl --context kind-converter -n converter-gitops-staging get deployments,statefulsets,pods,pvc
```

## Megfigyelhetőség

A helyi hibás konverziós próba után a Grafana dashboard frissült, és a konverziós riasztás a kézi ellenőrzés során megjelent a Prometheus Alerts oldalon. A mérőszámok, az SLI/SLO és a riasztás ellenőrzési menete az [OBSERVABILITY.md](OBSERVABILITY.md) fájlban található.

### Képernyőképek

Az alábbi Grafana-kép a dashboard forgalmi és konverziós adatait mutatja a kiválasztott `2026-11-16 08:00–12:00` időtartományban.

![Grafana dashboard forgalmi és konverziós adatokkal](evidence/observability-grafana-dashboard.png)

A Prometheus-kép igazolja, hogy a `ConversionSLOHighBurnRate` szabály betöltődött. A rögzítés pillanatában az állapota `INACTIVE`, ezért ez a kép önmagában nem bizonyítja a riasztás aktív állapotát. Ehhez olyan új képernyőkép kell, amelyen a riasztás `FIRING` állapotú.

![Prometheus riasztási szabályok; a konverziós riasztás ekkor inaktív](evidence/observability-prometheus.png)

## Helyreállítás

2026-12-09-én a `converter-dev` kézi Helm környezetben sikeresen visszaállt az 1-es revízióra. A Helm a visszaállítást 3-as revízióként rögzítette; az API readiness végpont `ready` választ adott, az API és web Deployment `1/1` állapotba került, a PVC-k `Bound` állapotban maradtak. A folyamat leírása a [DEPLOYMENT.md rollback részében](DEPLOYMENT.md#kipróbált-helm-rollback), a revízió- és utóellenőrzési kimenet az [evidence/helm-rollback.md](evidence/helm-rollback.md) fájlban található.

## Generált jelentések

A vizsgálati jelentések és SBOM-ok a GitHub Actions artifactjeiben érhetők el, a megőrzési időt a [README](README.md) ismerteti. A helyi vizsgálatok kimenete a `reports/` könyvtárban keletkezik; ezt a teljes könyvtárat és a Trivy cache-t nem kell a Gitbe másolni.

Tartós, a CI artifactek lejárta után is ellenőrizhető beadási bizonyítékhoz egy sikeres `main` futásból érdemes kiválasztani a következő fájlokat, és a futás commit SHA-ja alatti mappába másolni, például `evidence/ci/<commit-sha>/`:

- `security-gate.json` — a kapu végső döntése és részletes ellenőrzései;
- `filesystem-secret-scan.json`, `git-history-secret-scan.json`, `pip-audit.json` és `npm-audit.json` — titok- és függőségvizsgálatok eredményei;
- `backend-image-scan.json`, `frontend-image-scan.json`, `container-scan-metadata.json` és `container-image-manifest.json` — image-vizsgálati eredmények és azok verzióadatai;
- `backend-sbom.spdx.json`, `frontend-sbom.spdx.json`, valamint a két `.sigstore.json` bundle — SBOM-ok és aláírási bizonyítékok.

Ezeket egyetlen zöld, beadott commitot ellenőrző CI-futásból kell venni, és melléjük egy rövid `README.md`-ben felírni a futás linkjét, dátumát és commit SHA-ját. Ne kerüljön ide sikertelen vagy régi futás riportja, titokérték, helyi cache vagy a teljes konténer image artifact. A reportok archiválása tartósabb bizonyítékot ad; az Actions link önmagában is elég, amíg a futás és artifactjei elérhetők.

Az `evidence/` a [Helm rollback kimenetét](evidence/helm-rollback.md) és a fenti observability képernyőképeket őrzi. GitOps állapothoz a táblázat és az ellenőrző parancsok itt szerepelnek; a parancsok kimenete külön `evidence/gitops/` fájlba is menthető, ha önállóan újraellenőrizhető beadást szeretnél.
