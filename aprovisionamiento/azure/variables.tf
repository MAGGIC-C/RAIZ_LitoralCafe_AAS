variable "region" {
  description = "Región de Azure (Azure for Students solo permite: belgiumcentral, norwayeast, westus3, brazilsouth, chilecentral)."
  type        = string
  default     = "westus3"
}

variable "tamano_vm" {
  description = "Tamaño de la VM. Sin zona de disponibilidad. En westus3, B2as_v2 y casi toda la serie B están restringidas para Azure for Students."
  type        = string
  default     = "Standard_D2s_v4"
}

variable "llave_publica" {
  description = "Llave pública SSH para el usuario debian."
  type        = string
  default     = "~/.ssh/raiz_lab.pub"
}

variable "dns_label" {
  description = "Etiqueta DNS de la IP pública: <etiqueta>.westus3.cloudapp.azure.com. Debe ser única."
  type        = string
  default     = "raiz-litoralcafe"
}

variable "admin_cidr" {
  description = "Origen permitido para SSH. El Makefile pasa tu IP publica."
  type        = string
  default     = "127.0.0.1/32"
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
    expira      = "2026-12-31"
  }
}
