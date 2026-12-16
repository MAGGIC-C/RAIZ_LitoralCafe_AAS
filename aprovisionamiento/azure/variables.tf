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

variable "prefijo" {
  description = "Prefijo de nombres de recursos: raiz-<equipo>-<sitio>."
  type        = string
  default     = "raiz-e07-nube"
}

variable "etiquetas" {
  description = "Etiquetas obligatorias de la Ficha Maestra (6.6)."
  type        = map(string)
  default = {
    proyecto    = "raiz"
    equipo      = "e07"
    sitio       = "nube"
    responsable = "zS24013072"
    expira      = "2026-12-16"
  }
}
