# TruSSINet — Kubernetes Stop & Resume Guide

## Quick Stop (Keep All Data)

Stops all pods but **preserves PVCs** (postgres wallet data, tails files, node ledger data).

```bash
./k8s/deploy.sh down
```

---

## Full Wipe (Delete Everything Including Data)

Removes all pods, services, configmaps, secrets, **and PVCs**. Clean slate.

```bash
./k8s/deploy.sh down --purge
```

---

## Stop Only Minikube (Freeze the Whole Cluster)

Suspends the entire Minikube VM. All pods freeze exactly where they are.
Fastest option — no data loss, resumes in seconds.

```bash
minikube stop
```

Resume later with:
```bash
minikube start
```

---

## Pause / Unpause (Without Stopping Minikube)

Freezes all pod activity without killing the cluster.

```bash
# Pause
minikube pause

# Unpause
minikube unpause
```

---

## Scale Down Individual Components (Soft Stop)

Stop specific deployments without deleting them.

```bash
# Stop agents only
kubectl scale deployment issuer-agent holder-agent verifier-agent -n trussinet --replicas=0

# Stop everything except nodes + postgres
kubectl scale deployment issuer-agent holder-agent verifier-agent \
  tails-server ledger-explorer pgadmin indy-cli -n trussinet --replicas=0

# Stop indy nodes
kubectl scale statefulset indy-node1 indy-node2 indy-node3 indy-node4 -n trussinet --replicas=0
```

Bring them back with `--replicas=1`.

---

## Resume After `./k8s/deploy.sh down`

```bash
# 1. Re-apply namespace + configmaps + secrets (no rebuild needed)
kubectl apply -f k8s/00-namespace.yaml
kubectl apply -f k8s/02-configmaps/

# 2. Re-create genesis ConfigMap (if purged)
#    Only needed if you ran --purge
./k8s/setup-k8s.sh

# 3. Deploy everything
./k8s/deploy.sh up
```

---

## Resume After `minikube stop`

```bash
minikube start
# All pods come back automatically — nothing else needed
```

---

## Check Current State

```bash
# Pod status
./k8s/deploy.sh status

# All service URLs
./k8s/deploy.sh urls

# Watch pods live
kubectl get pods -n trussinet -w
```

---

## Decision Guide

| Situation | Command |
|---|---|
| Taking a short break (hours) | `minikube stop` |
| Pausing to free CPU/RAM | `minikube pause` |
| Done for the day, keep data | `./k8s/deploy.sh down` |
| Fresh restart, wipe everything | `./k8s/deploy.sh down --purge` |
| Only stop agents, keep ledger running | `kubectl scale deployment ...` |
