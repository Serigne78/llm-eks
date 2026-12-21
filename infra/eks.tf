module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  name               = "llm-eks"
  kubernetes_version = "1.37"

  vpc_id     = aws_vpc.main.id
  subnet_ids = [for s in aws_subnet.private : s.id]

  endpoint_private_access      = true
  endpoint_public_access       = true
  endpoint_public_access_cidrs = [var.my_ip_cidr]

  enable_cluster_creator_admin_permissions = true

  create_kms_key    = false
  encryption_config = null

  enabled_log_types                      = ["audit", "authenticator"]
  cloudwatch_log_group_retention_in_days = 7

  addons = {
    vpc-cni                = { before_compute = true }
    eks-pod-identity-agent = { before_compute = true }
    kube-proxy             = {}
    coredns                = {}
  }

  eks_managed_node_groups = {
    system = {
      instance_types = ["t3.large"]
      min_size       = 1
      max_size       = 2
      desired_size   = 1
    }

    # Nœuds GPU, éteints par défaut : on les allume avec la commande "gpu_on".
    gpu = {
      ami_type = "AL2023_x86_64_NVIDIA"
      # Par ordre de préférence : la g5.xlarge sert de secours quand AWS manque de g6.xlarge.
      instance_types = ["g6.xlarge", "g5.xlarge"]
      min_size       = 0
      max_size       = 2
      desired_size   = 0

      labels = { workload = "gpu" }

      # Seuls les pods qui tolèrent cette marque peuvent aller sur ces nœuds.
      taints = {
        gpu = {
          key    = "nvidia.com/gpu"
          value  = "true"
          effect = "NO_SCHEDULE"
        }
      }

      # Place les images et les données des pods sur le disque NVMe de 250 Go de la machine.
      cloudinit_pre_nodeadm = [{
        content_type = "application/node.eks.aws"
        content      = <<-EOT
          apiVersion: node.eks.aws/v1alpha1
          kind: NodeConfig
          spec:
            instance:
              localStorage:
                strategy: RAID0
        EOT
      }]
    }
  }
}

output "kubectl_config" {
  value = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region eu-north-1 --profile llm"
}

locals {
  gpu_scale = join(" ", [
    "aws eks update-nodegroup-config --cluster-name ${module.eks.cluster_name}",
    "--nodegroup-name ${split(":", module.eks.eks_managed_node_groups["gpu"].node_group_id)[1]}",
    "--region eu-north-1 --profile llm --scaling-config",
  ])
}

output "gpu_on" {
  value = "${local.gpu_scale} minSize=0,maxSize=2,desiredSize=1"
}

output "gpu_off" {
  value = "${local.gpu_scale} minSize=0,maxSize=2,desiredSize=0"
}
