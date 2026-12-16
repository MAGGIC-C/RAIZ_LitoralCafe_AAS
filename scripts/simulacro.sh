#!/usr/bin/env bash
# Ensayo del simulacro del auditor: rompe un componente a propósito para
# practicar la detección (Zabbix) y la recuperación (make reconstruir).
#   make romper C=<componente>      (lista: make romper)
set -euo pipefail
cd "$(dirname "$0")/.."

V="virsh -c qemu:///system"
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -i $HOME/.ssh/raiz_lab"
nube() { ssh $SSH_OPTS "debian@$(tofu -chdir=aprovisionamiento/azure output -raw ip_publica)" "$@"; }
vm_borrar() {   # borra la VM (definición); con "disco" también su disco del sistema
  $V destroy "$1" 2>/dev/null || true
  $V undefine "$1" --nvram 2>/dev/null || $V undefine "$1"
  if [ "${2:-}" = "disco" ]; then $V vol-delete "$1.qcow2" --pool default; fi
}

uso() {
  cat <<'TXT'
Componentes:
  idp            contenedores de Keycloak (hq-xal)        -> detecta: "Servicio caído: Keycloak (web)"
  monitoreo      contenedores de Zabbix (hq-xal)          -> detecta: el tablero deja de responder
  correo         docker-mailserver + webmail (ben-coa)    -> detecta: "Servicio caído: Correo SMTP/IMAP"
  nas            NFS y Samba (ben-coa)                    -> detecta: "Servicio caído: NAS NFS/SMB"
  dns            dnsmasq (hq-xal)                         -> detecta: "Servicio caído: DNS interno"
  vpn            túnel WireGuard (hq-xal)                 -> detecta: "Servicio caído: VPN hacia Azure"
  portal         contenedores del portal (Azure)          -> detecta: "Servicio caído: Portal (web)"
  portal-datos   borra los lotes de la base del portal    -> se recupera con: make restaurar-portal
  vm-hq | vm-coa | vm-hua | vm-cor
                 borra la VM (sus discos sobreviven)      -> detecta: agente no disponible (2 min)
  vm-coa-disco   borra la VM de Coatepec y su disco de sistema (el RAID del NAS sobrevive)
  nube           destruye todo Azure con OpenTofu         -> detecta: Portal y VPN caídos
Recuperación de cualquiera:  make reconstruir   (y para portal-datos: make restaurar-portal)
TXT
}

C="${1:-}"
echo "==> Rompiendo: ${C:-?}  ($(date +%H:%M:%S))"
case "$C" in
  idp)          ssh 10.10.1.10 'cd /opt/raiz/identidad && sudo docker compose down' ;;
  monitoreo)    ssh 10.10.1.10 'cd /opt/raiz/monitoreo && sudo docker compose down' ;;
  correo)       ssh 10.10.17.10 'cd /opt/raiz/correo && sudo docker compose down' ;;
  nas)          ssh 10.10.17.10 'sudo systemctl stop nfs-server smbd' ;;
  dns)          ssh 10.10.1.10 'sudo systemctl stop dnsmasq' ;;
  vpn)          ssh 10.10.1.10 'sudo systemctl stop wg-quick@wg0' ;;
  portal)       nube 'cd /opt/raiz/portal && sudo docker compose down' ;;
  portal-datos) nube 'cd /opt/raiz/portal && sudo docker compose exec -T db psql -U portal -d portal -c "DELETE FROM lotes"' ;;
  vm-hq)        vm_borrar hq-xal-srv01 ;;
  vm-coa)       vm_borrar ben-coa-srv01 ;;
  vm-coa-disco) vm_borrar ben-coa-srv01 disco ;;
  vm-hua)       vm_borrar ben-hua-srv01 ;;
  vm-cor)       vm_borrar ben-cor-srv01 ;;
  nube)         tofu -chdir=aprovisionamiento/azure destroy -auto-approve ;;
  *)            uso; exit 1 ;;
esac
echo "==> Listo. Detéctalo en Zabbix y recupera con: make reconstruir"
