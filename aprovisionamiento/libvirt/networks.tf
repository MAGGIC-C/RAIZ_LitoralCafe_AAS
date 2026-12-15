resource "libvirt_network" "hq_xal_net" {
  name      = "hq-xal-net"
  autostart = true

  forward = {
    mode = "nat"
  }

  domain = {
    name       = "hq-xal.int.litoralcafe.mx"
    local_only = "yes"
  }

  ips = [
    {
      address = "10.10.0.1"
      netmask = "255.255.240.0"
      dhcp = {
        ranges = [
          {
            start = "10.10.1.100"
            end   = "10.10.15.250"
          }
        ]
      }
    }
  ]
}

resource "libvirt_network" "ben_coa_net" {
  name      = "ben-coa-net"
  autostart = true

  forward = {
    mode = "nat"
  }

  domain = {
    name       = "ben-coa.int.litoralcafe.mx"
    local_only = "yes"
  }

  ips = [
    {
      address = "10.10.16.1"
      netmask = "255.255.240.0"
      dhcp = {
        ranges = [
          {
            start = "10.10.17.100"
            end   = "10.10.31.250"
          }
        ]
      }
    }
  ]
}

resource "libvirt_network" "ben_hua_net" {
  name      = "ben-hua-net"
  autostart = true

  forward = {
    mode = "nat"
  }

  domain = {
    name       = "ben-hua.int.litoralcafe.mx"
    local_only = "yes"
  }

  ips = [
    {
      address = "10.10.32.1"
      netmask = "255.255.240.0"
      dhcp = {
        ranges = [
          {
            start = "10.10.33.100"
            end   = "10.10.47.250"
          }
        ]
      }
    }
  ]
}

resource "libvirt_network" "ben_cor_net" {
  name      = "ben-cor-net"
  autostart = true

  forward = {
    mode = "nat"
  }

  domain = {
    name       = "ben-cor.int.litoralcafe.mx"
    local_only = "yes"
  }

  ips = [
    {
      address = "10.10.48.1"
      netmask = "255.255.240.0"
      dhcp = {
        ranges = [
          {
            start = "10.10.49.100"
            end   = "10.10.63.250"
          }
        ]
      }
    }
  ]
}
