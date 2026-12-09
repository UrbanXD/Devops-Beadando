# Helm rollback kimenet

**Dátum:** 2026-12-09  
**Klaszter:** `kind-converter`  
**Namespace:** `converter-dev`  
**Release:** `converter`

## Revíziók a visszaállítás előtt

```text
REVISION  UPDATED                     STATUS      CHART           APP VERSION  DESCRIPTION
1         Wed Dec 9 11:34:05 2026     superseded  converter-0.1.0  0.1.0        Install complete
2         Wed Dec 9 11:36:28 2026     deployed    converter-0.1.0  0.1.0        Upgrade complete
```

Az 1-es revízió image tagje `recovery-base-20261209103333`, a 2-esé `recovery-check-20261209103626` volt.

## Rollback eredménye

A `bash scripts/deploy-k8s.sh rollback development 1` parancs kimenetének lényeges része:

```text
Rollback was a success! Happy Helming!
NAME: converter
NAMESPACE: converter-dev
STATUS: deployed
REVISION: 3
DESCRIPTION: Rollback to 1
```

A rollback script az API és web Deployment sikeres rolloutját jelezte. Az utóellenőrzésben mindkettő `1/1`, az adatbázis StatefulSet `1/1`, az `api-data` és `postgres-data-db-0` PVC pedig `Bound` állapotú volt.

## Elérhetőségi ellenőrzés

```text
curl --fail http://localhost:5175/                 -> sikeres, a webalkalmazás HTML-je érkezett
curl --fail http://localhost:5175/api/health/ready -> {"status":"ready","service":"converter-api"}
```

## A próba hatóköre

A két tag ugyanazokat a helyi image ID-kat használta; a Kind node a második taghez újracímkézte a már betöltött image-eket. A próba a Helm revízió-visszaállítását és az alkalmazás utána következő elérhetőségét igazolja, hibás alkalmazásverziót nem használt.
