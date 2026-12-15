resource "libvirt_network" "raiz_lan" {
  name      = "raiz-lan"
  autostart = true

  forward = {
    mode = "nat"
  }

  domain = {
    name       = "int.litoralcafe.mx"
    local_only = "yes"
  }

  ips = [
    {
      address = "10.10.0.1"
      netmask = "255.255.0.0"
      dhcp = {
        ranges = [
          { start = "10.10.1.100", end = "10.10.15.250" },
          { start = "10.10.17.100", end = "10.10.31.250" },
          { start = "10.10.33.100", end = "10.10.47.250" },
          { start = "10.10.49.100", end = "10.10.63.250" }
        ]
      }
    }
  ]
}
