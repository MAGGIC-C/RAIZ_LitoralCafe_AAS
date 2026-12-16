variable "region" {
  description = "Región de Azure (la política de Azure for Students solo permite 5)."
  type        = string
  default     = "westus2"
}

variable "tamano_vm" {
  description = "Tamaño de la VM. Sin zona de disponibilidad (restricción de la suscripción)."
  type        = string
  default     = "Standard_B2as_v2"
}

variable "llave_publica" {
  description = "Llave pública SSH para el usuario debian."
  type        = string
  default     = "~/.ssh/raiz_lab.pub"
}

variable "dns_label" {
  description = "Etiqueta DNS de la IP pública: <etiqueta>.westus2.cloudapp.azure.com. Debe ser única."
  type        = string
  default     = "raiz-litoralcafe"
}

variable "admin_cidr" {
  description = "Origen permitido para SSH. Laboratorio: abierto con llave; luego se restringe a la VPN."
  type        = string
  default     = "*"
}

variable "etiquetas" {
  type = map(string)
  default = {
    proyecto = "raiz"
    entorno  = "laboratorio"
  }
}
