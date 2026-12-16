# VMs Debian 13 — HQ-XAL, BEN-COA, BEN-HUA

locals {
  vms_debian = {
    "hq-xal-srv01" = {
      sede      = "hq-xal"
      hostname  = "hq-xal-srv01"
      ip        = "10.10.1.10"
      gateway   = "10.10.0.1"
      memory_mb = 4096
      vcpu      = 2
    }
    "ben-coa-srv01" = {
      sede      = "ben-coa"
      hostname  = "ben-coa-srv01"
      ip        = "10.10.17.10"
      gateway   = "10.10.0.1"
      memory_mb = 2048
      vcpu      = 2
    }
    "ben-hua-srv01" = {
      sede      = "ben-hua"
      hostname  = "ben-hua-srv01"
      ip        = "10.10.33.10"
      gateway   = "10.10.0.1"
      memory_mb = 1024
      vcpu      = 1
    }
  }
}

# ---------- Imagen base (compartida por las 3 VM) ----------
resource "libvirt_volume" "deb_base" {
  name = "raiz-debian13-base.qcow2"
  pool = var.pool
  target = {
    format = {
      type = "qcow2"
    }
  }
  create = {
    content = {
      url = var.imagen_base_debian
    }
  }
}

# ---------- Disco derivado por VM ----------
resource "libvirt_volume" "deb_disk" {
  for_each = local.vms_debian

  name     = "${each.key}.qcow2"
  pool     = var.pool
  capacity = 10737418240

  target = {
    format = {
      type = "qcow2"
    }
  }

  backing_store = {
    path = libvirt_volume.deb_base.path
    format = {
      type = "qcow2"
    }
  }
}

# ---------- Discos del RAID del NAS (solo ben-coa-srv01) ----------
locals {
  discos_nas = ["vdb", "vdc"]
}

resource "libvirt_volume" "nas_disk" {
  for_each = toset(local.discos_nas)

  name     = "ben-coa-srv01-nas-${each.key}.qcow2"
  pool     = var.pool
  capacity = 5368709120

  target = {
    format = {
      type = "qcow2"
    }
  }
}

# ---------- Cloud-init por VM (hostname + IP fija + llave SSH) ----------
resource "libvirt_cloudinit_disk" "deb_seed" {
  for_each = local.vms_debian

  name = "${each.key}-cloudinit"

  user_data = <<-CLOUD
    #cloud-config
    hostname: ${each.value.hostname}
    fqdn: ${each.value.hostname}.int.litoralcafe.mx
    users:
      - name: debian
        sudo: ALL=(ALL) NOPASSWD:ALL
        shell: /bin/bash
        ssh_authorized_keys:
          - ${trimspace(file(pathexpand(var.llave_publica)))}
    write_files:
      - path: /etc/netplan/50-cloud-init.yaml
        content: |
          network:
            version: 2
            ethernets:
              all-en:
                match:
                  name: "e*"
                addresses:
                  - ${each.value.ip}/16
                routes:
                  - to: default
                    via: ${each.value.gateway}
                nameservers:
                  addresses: [${each.value.gateway}]
        permissions: '0600'
    runcmd:
      - netplan apply
  CLOUD

  meta_data = <<-META
    instance-id: ${each.key}-001
    local-hostname: ${each.value.hostname}
  META
}

# ---------- Volumen ISO de cloud-init por VM ----------
resource "libvirt_volume" "deb_seed_volume" {
  for_each = local.vms_debian

  name = "${each.key}-cloudinit.iso"
  pool = var.pool

  create = {
    content = {
      url = libvirt_cloudinit_disk.deb_seed[each.key].path
    }
  }
}

# ---------- Dominio (VM) por sede ----------
resource "libvirt_domain" "deb" {
  for_each = local.vms_debian

  name        = each.key
  memory      = each.value.memory_mb
  memory_unit = "MiB"
  vcpu        = each.value.vcpu
  type        = "kvm"

  cpu = {
    mode = "host-passthrough"
  }

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
  }

  devices = {
    serial = [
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

    disks = concat([
      {
        source = {
          volume = {
            pool   = libvirt_volume.deb_disk[each.key].pool
            volume = libvirt_volume.deb_disk[each.key].name
          }
        }
        target = {
          dev = "vda"
          bus = "virtio"
        }
        driver = {
          type = "qcow2"
        }
      },
      {
        device = "cdrom"
        source = {
          volume = {
            pool   = libvirt_volume.deb_seed_volume[each.key].pool
            volume = libvirt_volume.deb_seed_volume[each.key].name
          }
        }
        target = {
          dev = "sda"
          bus = "sata"
        }
      }
      ], [
      for dev in(each.key == "ben-coa-srv01" ? local.discos_nas : []) : {
        source = {
          volume = {
            pool   = libvirt_volume.nas_disk[dev].pool
            volume = libvirt_volume.nas_disk[dev].name
          }
        }
        target = {
          dev = dev
          bus = "virtio"
        }
        driver = {
          type = "qcow2"
        }
      }
    ])

    interfaces = [
      {
        type  = "network"
        model = { type = "virtio" }
        source = {
          network = {
            network = libvirt_network.raiz_lan.name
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
  }
  running = true
}
