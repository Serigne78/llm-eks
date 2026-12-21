# llm-eks

Servir un LLM open source sur Kubernetes (AWS EKS) avec vLLM, puis mesurer ce qu'apporte un routage adapté aux LLM (llm-d) face à un Service Kubernetes classique.

> **Projet en cours.** Infrastructure en Terraform, modèle Qwen3-8B servi par vLLM sur un GPU NVIDIA L4, interface de chat et monitoring en place. Prochaine étape : llm-d et le benchmark.

## Aperçu

**SerigneGPT** : Open WebUI personnalisé, branché sur vLLM. Ici, Qwen3-8B tourne sur une `g6.xlarge`.

![Conversation dans SerigneGPT](docs/images/serignegpt-conversation.jpg)

**Le tableau de bord vLLM dans Grafana**, pendant un test de charge de 3 minutes : 6 conversations en parallèle, avec un long message système commun.

![Latence et débit de vLLM](docs/images/grafana-vllm-latence-debit.jpg)

![Temps avant le premier token et occupation du KV cache](docs/images/grafana-vllm-ttft-kv-cache.jpg)

Ce que montrent ces graphiques, d'après Prometheus :

| Mesure | Valeur |
|---|---|
| Requêtes traitées en même temps | jusqu'à 6, aucune en attente |
| Temps médian avant le premier token | environ 0,18 s |
| Temps médian entre deux tokens | environ 63 ms, soit environ 16 tokens/s par conversation |
| Débit de génération | jusqu'à environ 87 tokens/s au total |
| Occupation du KV cache | jusqu'à environ 30 % |
| Taux de réussite du cache de préfixe | environ 97 % |

Le message système commun n'est calculé qu'une fois : vLLM réutilise ensuite son KV cache. C'est pour cela que le débit de lecture des messages dépasse 1 000 tokens/s alors que le temps avant le premier token reste bas. llm-d cherche à exploiter cet effet sur plusieurs GPU.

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
- [x] Nœuds GPU éteints par défaut, réservés par un taint, avec un type de machine de secours
- [x] vLLM sur GPU, avec Qwen3-8B
- [x] Interface : Open WebUI, personnalisée
- [x] Monitoring : Prometheus et Grafana, avec le tableau de bord vLLM
- [ ] Lecture des fichiers joints dans l'interface
- [ ] Benchmark : Service classique contre llm-d
- [ ] HTTPS, authentification et durcissement

## Organisation

| Chemin | Rôle |
|---|---|
| `bootstrap/` | Crée le bucket S3 qui stocke le state Terraform |
| `infra/` | Réseau, cluster EKS et nœuds GPU : créés et détruits à chaque session |
| `k8s/nvidia-values.yaml` | Plugin NVIDIA, limité aux nœuds GPU |
| `k8s/vllm.yaml` | vLLM et son Service |
| `k8s/open-webui-values.yaml`, `k8s/open-webui-theme.yaml` | L'interface et son thème |
| `k8s/monitoring-values.yaml` | Prometheus et Grafana (`kube-prometheus-stack`) |
| `k8s/vllm-podmonitor.yaml` | Dit à Prometheus de lire les métriques de vLLM |
| `k8s/grafana-dashboard-vllm.yaml` | Le tableau de bord officiel de vLLM, chargé automatiquement |
| `docs/images/` | Captures d'écran |

Le bootstrap a son propre state : le cluster est détruit après chaque session, le bucket doit rester.

## Utilisation

Prérequis : Terraform 1.10 ou plus récent, AWS CLI 2.32 ou plus récent, kubectl, Helm, un profil AWS nommé `llm-tf`, et un quota de machines GPU accordé par AWS.

Le nom du bucket est unique dans tout AWS. Pour réutiliser ce code, remplacez-le dans `bootstrap/main.tf`. Au tout premier déploiement, le bucket n'existe pas encore :

1. retirez temporairement le bloc `backend "s3"` ;
2. lancez `terraform init`, puis `terraform apply` ;
3. remettez le bloc et lancez `terraform init -migrate-state`.

À chaque session :

1. dans `infra/`, copiez `terraform.tfvars.example` en `terraform.tfvars`, mettez-y votre adresse IP publique, puis lancez `terraform apply` ;
2. installez le plugin NVIDIA, appliquez `k8s/vllm.yaml`, puis allumez le GPU avec la commande affichée par `terraform output -raw gpu_on` ;
3. installez Open WebUI et le monitoring avec Helm, et ouvrez-les avec `kubectl port-forward` ;
4. en fin de session, désinstallez les applications, puis lancez `terraform destroy` : le cluster, la NAT gateway et les GPU sont facturés à l'heure.

## Sécurité

- Identifiants AWS temporaires, sans clé d'accès permanente
- Aucun secret ni state dans Git ; le mot de passe de Grafana est généré dans le cluster
- Accès public au bucket entièrement bloqué
- `prevent_destroy` sur le bucket du state
- Nœuds en sous-réseaux privés, sans adresse IP publique
- API du cluster joignable depuis une seule adresse IP, avec journaux d'audit
- IMDSv2 obligatoire sur les nœuds
- Pods sans privilège, sans capacité Linux et sans jeton Kubernetes ; images et modèle à version figée
- Interface et Grafana accessibles uniquement par un tunnel `kubectl port-forward`
