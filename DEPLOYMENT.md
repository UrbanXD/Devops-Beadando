# Kubernetes telepítés

A konverter helyi Kind-klaszteren futtatható külön fejlesztői és staging környezetben. A Helm chart leírja az alkalmazás, az adatbázis és a tárolók erőforrásait. A két környezet külön namespace-t és külön adatokat kap.

## Szükséges eszközök

- Docker
- Kind
- kubectl
- Helm 3
- Python 3 (OpenSSL opcionális)

## Fejlesztői telepítés

A script létrehozza a `converter` nevű Kind-klasztert, ha még nem létezik. Meglévő klasztert újrahasznál, így nem kell kézzel ismét létrehozni. Az alapértelmezett kubectl context `kind-converter`.

```sh
IMAGE_TAG="dev-$(date -u +%Y%m%d%H%M%S)"
bash scripts/deploy-k8s.sh development "$IMAGE_TAG"
```

A telepítő egy menetben felépíti és betölti az image-eket, létrehozza a namespace-t és a titkokat, futtatja a Helm kiadást, majd ellenőrzi a podokat. Minden új buildhez új tag szükséges; létező taget a script nem épít fel újra.

Ha a Kind-klaszter neve eltér az alapértelmezettől, a név megadható a parancs végén:

```sh
bash scripts/deploy-k8s.sh development "$IMAGE_TAG" converter-stage
```

Eltérő Kubernetes context esetén a `KUBE_CONTEXT` változó adható meg, például: `KUBE_CONTEXT=kind-converter bash scripts/deploy-k8s.sh development "$IMAGE_TAG"`.

## Elérés és ellenőrzés

```sh
kubectl --context kind-converter -n converter-dev get pods,svc,pvc
kubectl --context kind-converter -n converter-dev port-forward svc/web 5173:80
```

A port-forward parancsot hagyd futni egy terminálban; a `curl` parancsok külön terminálból futnak:

```sh
curl --fail http://localhost:5173/
curl --fail http://localhost:5173/api/health/ready
```

A `ready` válasz az adatbázis-kapcsolatot is ellenőrzi.

## Staging kiadás

Ugyanaz az image-tag telepíthető stagingre. Így a kipróbált image jut tovább, új build nélkül:

```sh
bash scripts/deploy-k8s.sh staging "$IMAGE_TAG"
kubectl --context kind-converter -n converter-staging get pods,svc,pvc
```

Fejlesztői és staging környezetben külön PostgreSQL-adatbázis, fájltár és `converter-runtime` Secret jön létre. A Secret értékeit a script első telepítéskor véletlenszerűen előállítja, majd következő kiadáskor ugyanazokat használja újra. Az értékek nem kerülnek a Gitbe.

## Verzióváltás és visszaállítás

Új verzióhoz új taggel telepíts:

```sh
NEXT_IMAGE_TAG="check-2"
bash scripts/deploy-k8s.sh development "$NEXT_IMAGE_TAG"
```

A Helm kiadás revízióinak megtekintése és visszaállítása:

```sh
helm history converter --kube-context kind-converter -n converter-dev
bash scripts/deploy-k8s.sh rollback development 1
helm status converter --kube-context kind-converter -n converter-dev
```

A `1` helyére a `helm history` kimenetében látható korábbi, működő revízió száma kerül. Hibás telepítéskor a script megjeleníti a podállapotot, eseményeket és web pod naplóját.

A Helm a Kubernetes-erőforrások és image-verziók korábbi állapotát állítja vissza; az adatbázis-sémát, PostgreSQL-adatokat és konverziós fájlokat nem. Új adatbázis-migrációnál ezért előre- és visszafelé kompatibilis kiadási sorrend szükséges. A namespace törlése az ott tárolt adatokat is eltávolíthatja.

### Kipróbált Helm rollback

2026-12-09-én a Kind `kind-converter` klaszter `converter-dev` namespace-ében a rollback folyamat sikeresen lefutott.

- A `recovery-base-20261209103333` image taggel telepített alapverzió Helm 1-es revízióként, `deployed` állapotban futott.
- A `recovery-check-20261209103626` taggel végrehajtott frissítés a 2-es revíziót hozta létre; az API és a web Deployment sikeresen rolloutolt.
- A `bash scripts/deploy-k8s.sh rollback development 1` parancs sikeresen visszaállította az 1-es revíziót. A Helm ezt új, 3-as revízióként rögzítette `Rollback to 1` leírással.
- A visszaállítás után az API és web Deployment `1/1` kész állapotba került, az adatbázis `1/1` futott, az alkalmazás és az adatbázis PVC-je `Bound` maradt.
- A `curl --fail http://localhost:5175/` kérés visszaadta a webalkalmazást, a `curl --fail http://localhost:5175/api/health/ready` válasza `{"status":"ready","service":"converter-api"}` volt.

A `recovery-check` tag ugyanazokat az image ID-kat használta, mint az alapverzió; a Kind node új tagként vette fel a már meglévő image-eket. A próba a Helm revízióváltást, visszaállítást és az alkalmazás újbóli elérhetőségét igazolja, külön hibás image-et nem telepített.

## GitOps kiadás Argo CD-vel

A GitOps kiadás külön `converter-gitops-dev` és `converter-gitops-staging` namespace-t használ. Ezek nem a kézi Helm kiadás namespace-ei. Egy Kubernetes-erőforráscsoportot csak az egyik módszer kezeljen.

A `main` ágra merge-elt változásoknál a CI előbb tesztel, image-et épít, biztonsági vizsgálatokat és security gate-et futtat, majd a sikeres ellenőrzés után a már vizsgált image artifactet publikálja a GitHub Container Registrybe. A publikált image commit SHA taget és registry digestet kap. A CI ezután fejlesztői promotion PR-t nyit, amely a Gitben rögzíti mindkét image digestjét. A deployment csak a PR merge-e után indul: az Argo CD a `main` ágat figyeli és automatikusan összehangolja a klasztert a charttal. A CI nem kap Kubernetes-hozzáférést.

A GitOps használatának előfeltételei:

- A GitOps fájlok merge-elve vannak a `main` ágba, és az előkészítendő környezet értékfájlában már mindkét image digest szerepel.
- A backend és frontend GHCR package publikusan olvasható a klaszterből. Privát package-hez külön, klaszteroldali `imagePullSecret`-kezelés szükséges.
- A GitHub repository Actions beállításainál engedélyezett a workflow-k pull request létrehozása. A workflow csak a `main` ágon merge-elt, ellenőrzött változások után publikál image-et.
- A bootstrap script helyi Kind klasztert, `kubectl`-t és `python3`-at használ. A hiányzó runtime Secret értékeit OpenSSL-lel, vagy annak hiányában Python `secrets` modullal állítja elő.

Fejlesztői környezet előkészítése és Argo CD telepítése:

```sh
bash scripts/bootstrap-gitops.sh development
```

Másik Kind klaszter vagy Kubernetes context esetén:

```sh
KUBE_CONTEXT=kind-converter-stage bash scripts/bootstrap-gitops.sh development converter-stage
```

Az alkalmazás állapota és a workloadok:

```sh
kubectl --context kind-converter -n argocd get applications
kubectl --context kind-converter -n converter-gitops-dev get deployments,statefulsets,pods,pvc
```

Az Argo CD Application a Helm chartot rendereli, az erőforrás-életciklust az Argo CD kezeli. Az automatikus sync mellett a `selfHeal` visszaigazítja a klaszterben kézzel módosított eltéréseket; az automatikus `prune` kikapcsolva marad, hogy egy Gitből törölt erőforrás vagy értékfájl ne törölje automatikusan a tárolókat. Az árva erőforrások eltávolítása külön, ellenőrzött művelet.

Staging promotion fejlesztői ellenőrzés után:

```sh
python3 scripts/update-gitops-values.py promote development staging
```

A parancs a fejlesztői értékfájlból ugyanazokat a repository-, tag- és digestértékeket másolja át a staging fájlba. A staging változás külön PR-ként review-zható és merge-elhető. Ez nem épít új image-et. A merge után a staging Application telepítése:

```sh
bash scripts/bootstrap-gitops.sh staging
```

GitOps visszaállítás a hibás promotion commit visszavonásával:

```sh
git revert <promotion-commit>
```

A revertet merge-elve az Argo CD az előző Gitben tárolt image digestre és chartállapotra áll vissza. GitOps namespace-ben a Helm CLI `rollback` parancsa nem használható; az helyi, közvetlenül Helm által kezelt kiadáshoz tartozik. A `GITHUB_TOKEN` által nyitott promotion PR ellenőrzéseit a GitHub beállításaitól függően karbantartónak jóvá kell hagynia.

## Fájlok és döntések

- `deploy/helm/converter/` — API, web, PostgreSQL, PVC-k és ellenőrző probe-ok Helm chartja.
- `values-development.yaml`, `values-staging.yaml` — környezetenkénti tárolóméretek és image-beállítások.
- `scripts/deploy-k8s.sh` — klaszter, build, telepítés, titkok és rollback egy scriptben.
- `deploy/argocd/applications/` — Argo CD Application deklarációk.
- `values-gitops-development.yaml`, `values-gitops-staging.yaml` — GitOps környezetek image digestjei.
- `scripts/bootstrap-gitops.sh` — Argo CD és kiválasztott GitOps környezet előkészítése.
- `scripts/publish-gitops-images.sh` — ellenőrzött CI image artifact publikálása GHCR-be.
- `scripts/create-gitops-promotion-pr.sh` — fejlesztői image promotion PR létrehozása/frissítése.
- `scripts/update-gitops-values.py` — digest értékek beállítása, validálása és környezetek közötti promotionja.

Az API környezetenként egy példánnyal fut, mert a konverziós fájltár `ReadWriteOnce` PVC-t használ. A Kubernetes namespace-ek elkülönítik az erőforrásokat, de önmagukban nem biztonsági határok. A refresh cookie HTTPS-beállítása csak TLS-es ingress vagy proxy bevezetése után kapcsolható be.
