output "ip_publica" {
  value = azurerm_public_ip.app.ip_address
}

output "fqdn" {
  value = azurerm_public_ip.app.fqdn
}

output "ssh" {
  value = "ssh -i ~/.ssh/raiz_lab debian@${azurerm_public_ip.app.ip_address}"
}

output "cuenta_respaldos" {
  value = azurerm_storage_account.respaldos.name
}
