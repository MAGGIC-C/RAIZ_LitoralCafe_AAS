variable "imagen_base_debian" {
  description = "Ruta de la imagen qcow2 base de Debian 13"
  type        = string
  default     = "/var/lib/libvirt/images/debian-13-genericcloud-amd64.qcow2"
}

variable "llave_publica" {
  description = "Ruta de la llave pública SSH para cloud-init"
  type        = string
  default     = "~/.ssh/raiz_lab.pub"
}

variable "pool" {
  description = "Pool de almacenamiento de libvirt"
  type        = string
  default     = "default"
}

variable "imagen_base_windows" {
  description = "Imagen qcow2 base de Windows Server 2025 (preparada una vez, ver scripts/imagen-windows/)"
  type        = string
  default     = "/var/lib/libvirt/images/windows-server-2025-base.qcow2"
}

variable "imagen_iso_windows" {
  description = "Ruta del ISO de Windows Server 2025 para instalación inicial"
  type        = string
  default     = "/var/lib/libvirt/images/WindowsServer2025.iso"
}
