resource "azurerm_resource_group" "raiz" {
  name     = "${var.prefijo}-rg"
  location = var.region
  tags     = var.etiquetas
}

resource "azurerm_virtual_network" "nube" {
  name                = "${var.prefijo}-vnet"
  address_space       = ["10.20.0.0/16"]
  location            = azurerm_resource_group.raiz.location
  resource_group_name = azurerm_resource_group.raiz.name
  tags                = var.etiquetas
}

resource "azurerm_subnet" "app" {
  name                 = "${var.prefijo}-app"
  resource_group_name  = azurerm_resource_group.raiz.name
  virtual_network_name = azurerm_virtual_network.nube.name
  address_prefixes     = ["10.20.1.0/24"]
}

resource "azurerm_public_ip" "app" {
  name                = "${var.prefijo}-app01-ip"
  location            = azurerm_resource_group.raiz.location
  resource_group_name = azurerm_resource_group.raiz.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = var.dns_label
  tags                = var.etiquetas
}

resource "azurerm_network_security_group" "app" {
  name                = "${var.prefijo}-app01-nsg"
  location            = azurerm_resource_group.raiz.location
  resource_group_name = azurerm_resource_group.raiz.name
  tags                = var.etiquetas

  security_rule {
    name                       = "ssh"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.admin_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "https"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "wireguard"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*"
    destination_port_range     = "51820"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface" "app" {
  name                = "${var.prefijo}-app01-nic"
  location            = azurerm_resource_group.raiz.location
  resource_group_name = azurerm_resource_group.raiz.name
  tags                = var.etiquetas

  ip_configuration {
    name                          = "interna"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.20.1.10"
    public_ip_address_id          = azurerm_public_ip.app.id
  }
}

resource "azurerm_network_interface_security_group_association" "app" {
  network_interface_id      = azurerm_network_interface.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_linux_virtual_machine" "app" {
  name                = "${var.prefijo}-app01"
  computer_name       = "nube-app01"
  location            = azurerm_resource_group.raiz.location
  resource_group_name = azurerm_resource_group.raiz.name
  size                = var.tamano_vm
  admin_username      = "debian"
  tags                = var.etiquetas

  # Identidad administrada: la VM sube respaldos al Blob sin llaves ni SAS
  identity {
    type = "SystemAssigned"
  }

  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.app.id]

  admin_ssh_key {
    username   = "debian"
    public_key = file(pathexpand(var.llave_publica))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = "Debian"
    offer     = "debian-13"
    sku       = "13-gen2"
    version   = "latest"
  }
}

# ---------- Respaldos del portal en Blob Storage (U4) ----------
data "azurerm_client_config" "actual" {}

resource "azurerm_storage_account" "respaldos" {
  # Nombre global único derivado de la suscripción (sin secretos en el repo)
  name                            = "raize07resp${substr(sha1(data.azurerm_client_config.actual.subscription_id), 0, 8)}"
  resource_group_name             = azurerm_resource_group.raiz.name
  location                        = azurerm_resource_group.raiz.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = var.etiquetas
}

resource "azurerm_storage_container" "respaldos" {
  name                  = "respaldos"
  storage_account_id    = azurerm_storage_account.respaldos.id
  container_access_type = "private"
}

resource "azurerm_role_assignment" "vm_respaldos" {
  scope                = azurerm_storage_account.respaldos.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_linux_virtual_machine.app.identity[0].principal_id
}
