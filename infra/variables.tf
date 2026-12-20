variable "my_ip_cidr" {
  description = "Adresse IP publique autorisée à joindre l'API du cluster, au format x.x.x.x/32"
  type        = string

  validation {
    condition     = can(cidrhost(var.my_ip_cidr, 0)) && endswith(var.my_ip_cidr, "/32")
    error_message = "Donne une seule adresse IPv4 au format x.x.x.x/32."
  }
}
