# ============================================================
# VM Windows Server 2025 — BEN-COR (Active Directory)
# Modo: clon desde imagen base (sin AD, ad.yml lo promueve)
# ============================================================

locals {
  win_vm = {
    name      = "ben-cor-srv01"
    hostname  = "ben-cor-srv01"
    ip        = "10.10.49.10"
    gateway   = "10.10.0.1"
    network   = "raiz-lan"
    memory_mb = 4096
    vcpu      = 2
    disk_gb   = 40
  }
}

# ---------- Disco derivado desde la base ----------
resource "libvirt_volume" "win_disk" {
  name     = "${local.win_vm.name}.qcow2"
  pool     = var.pool
  capacity = local.win_vm.disk_gb * 1024 * 1024 * 1024

  target = {
    format = {
      type = "qcow2"
    }
  }

  backing_store = {
    path   = "/var/lib/libvirt/images/windows-server-2025-base.qcow2"
    format = {
      type = "qcow2"
    }
  }
}

# ---------- Dominio (VM) ----------
resource "libvirt_domain" "win" {
  name        = local.win_vm.name
  memory      = local.win_vm.memory_mb
  memory_unit = "MiB"
  vcpu        = local.win_vm.vcpu
  type        = "kvm"
  autostart   = true

  cpu = {
    mode = "host-passthrough"
  }

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
    boot_devices = [
      { dev = "hd" },
    ]
    loader          = "/usr/share/OVMF/OVMF_CODE_4M.secboot.fd"
    loader_readonly = "yes"
    loader_type     = "pflash"
    loader_secure   = "yes"
    nv_ram = {
      nv_ram   = "/var/lib/libvirt/qemu/nvram/ben-cor-srv01_VARS.fd"
      template = "/usr/share/OVMF/OVMF_VARS_4M.ms.fd"
      format   = "raw"
    }
  }

  features = {
    acpi = true
    apic = {}
    smm = {
      state = "on"
    }
  }

  devices = {
    disks = [
      {
        source = {
          volume = {
            pool   = libvirt_volume.win_disk.pool
            volume = libvirt_volume.win_disk.name
          }
        }
        target = {
          dev = "sda"
          bus = "sata"
        }
        driver = {
          type = "qcow2"
        }
      }
    ]

    interfaces = [
      {
        type  = "network"
        model = { type = "e1000e" }
        source = {
          network = {
            network = local.win_vm.network
          }
        }
      }
    ]

    graphics = [
      {
        vnc = {
          auto_port = true
          listen    = "127.0.0.1"
        }
      }
    ]

    serials = [
      {
        type = "pty"
      }
    ]

    consoles = [
      {
        type = "pty"
        target = {
          type = "serial"
          port = 0
        }
      }
    ]
  }

  running = true
}
