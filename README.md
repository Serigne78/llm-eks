# llm-eks

Servir un LLM open source sur Kubernetes (AWS EKS) avec vLLM, puis mesurer ce qu'apporte un routage adapté aux LLM (llm-d) face à un Service Kubernetes classique.

> **Projet en cours.** Le stockage du state, le réseau et le cluster EKS sont écrits en Terraform ; le modèle vient ensuite.

## Objectifs

- Comprendre comment un modèle est servi : mémoire GPU, KV cache, batching
- Comparer llm-d à un Service Kubernetes classique, avec des mesures
- Sécuriser la plateforme et maîtriser son coût
- Pouvoir tout détruire et tout recréer à partir du code

## Architecture cible

```
Utilisateur
    │
    ▼
Open WebUI               interface de chat
    │
    ▼
llm-d                    choisit le meilleur pod
    │
    ├──────────────┐
    ▼              ▼
vLLM, pod 1    vLLM, pod 2     un GPU chacun
    │              │
    └──────┬───────┘
           ▼
Prometheus + Grafana     métriques
```

## Avancement

- [x] State Terraform distant : bucket S3 privé, chiffré et versionné
- [x] Réseau : VPC, sous-réseaux publics et privés, NAT gateway
- [x] Cluster EKS : nœud CPU en réseau privé, API limitée à une adresse IP
- [ ] vLLM sur GPU
- [ ] Monitoring : Prometheus et Grafana
- [ ] Interface : Open WebUI
- [ ] Benchmark : Service classique contre llm-d
- [ ] HTTPS, authentification et durcissement

## Organisation

| Dossier | Rôle |
|---|---|
| `bootstrap/` | Crée le bucket S3 qui stocke le state Terraform |
| `infra/` | Réseau, puis cluster EKS : créé et détruit à chaque session |

Le bootstrap a son propre state : le cluster est détruit après chaque session, le bucket doit rester.

## Utilisation

Prérequis : Terraform 1.10 ou plus récent, AWS CLI 2.32 ou plus récent, et un profil AWS nommé `llm-tf`.

Le nom du bucket est unique dans tout AWS. Pour réutiliser ce code, remplacez-le dans `bootstrap/main.tf`. Au tout premier déploiement, le bucket n'existe pas encore :

1. retirez temporairement le bloc `backend "s3"` ;
2. lancez `terraform init`, puis `terraform apply` ;
3. remettez le bloc et lancez `terraform init -migrate-state`.

Pour le réseau et le cluster, dans `infra/` :

1. copiez `terraform.tfvars.example` en `terraform.tfvars` et mettez-y votre adresse IP publique ;
2. lancez `terraform init`, puis `terraform apply` ;
3. en fin de session, lancez `terraform destroy` : le cluster et la NAT gateway sont facturés à l'heure.

## Sécurité

- Identifiants AWS temporaires, sans clé d'accès permanente
- Aucun secret ni state dans Git
- Accès public au bucket entièrement bloqué
- `prevent_destroy` sur le bucket du state
- Nœuds en sous-réseaux privés, sans adresse IP publique
- API du cluster joignable depuis une seule adresse IP, avec journaux d'audit
- IMDSv2 obligatoire sur les nœuds
