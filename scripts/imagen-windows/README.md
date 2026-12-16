# Imagen base de Windows Server 2025

El nodo `ben-cor-srv01` (BEN-COR) parte de una imagen base **construida una sola vez a mano**.
No está en Git (pesa ~15 GB). El resto (overlay, IP, AD) sí se crea por código.

- Ruta esperada: `/var/lib/libvirt/images/windows-server-2025-base.qcow2`
- ISO de origen: `/var/lib/libvirt/images/WindowsServer2025.iso`
  (Microsoft Evaluation Center, evaluación de 180 días, Windows Server 2025 Standard Core)
- `make prepare` comprueba que ambos archivos existan.

## Qué contiene la base (y qué NO)

Contiene: sistema instalado, nombre `ben-cor-srv01`, IP fija `10.10.49.10`, WinRM (HTTP 5985, Basic),
ping permitido y OpenSSH. **No contiene Active Directory**: el dominio `ad.litoralcafe.mx`
lo promueve `configuracion/playbooks/ad.yml`.

La contraseña del usuario `Administrador` debe ser la misma que `vault_windows_admin_password`
en el vault de Ansible. Nunca se escribe en este repositorio (`<SECRETO>`).

## Procedimiento

1. Instalar Windows Server 2025 Standard (Core) desde el ISO en una VM temporal creada con
   OpenTofu (variante de `vms_windows.tf` en modo instalación desde ISO: UEFI Secure Boot,
   disco SATA, NIC e1000e y VNC local). La instalación se completa a mano por VNC (`virt-viewer`).
   `autounattend.xml` de esta carpeta es solo referencia: no se usó en la instalación final.
2. Dentro de Windows (PowerShell como administrador):

```powershell
# 1. Renombrar el equipo (se reinicia)
Rename-Computer -NewName "ben-cor-srv01" -Force
Restart-Computer -Force

# 2. IP estática, gateway y DNS (después del reinicio)
New-NetIPAddress -InterfaceAlias "Ethernet" -IPAddress 10.10.49.10 -PrefixLength 20 -DefaultGateway 10.10.0.1
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 10.10.0.1

# 3. WinRM (HTTP 5985, Basic, AllowUnencrypted) -- solo laboratorio
Enable-PSRemoting -Force -SkipNetworkProfileCheck
Set-Item -Path WSMan:\localhost\Service\Auth\Basic -Value $true
Set-Item -Path WSMan:\localhost\Service\AllowUnencrypted -Value $true
Set-NetFirewallRule -DisplayGroup "Administración remota de Windows" -Profile Any -Enabled True

# 4. Permitir ping (ICMPv4)
netsh advfirewall firewall add rule name="Allow ICMPv4-In" dir=in action=allow protocol=icmpv4:8,any profile=any

# 5. SSH
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic
Set-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -Profile Any -Enabled True
```

3. Revisar el disco y apagar **limpiamente**:

```powershell
chkdsk C: /f
shutdown /s /t 0
```

4. Crear la base a partir del disco de esa VM con `qemu-img convert` (**no con `cp`**), para
   obtener una imagen independiente y compacta, sin cadena de respaldo:

```bash
sudo qemu-img convert -O qcow2 <disco-de-la-VM-temporal> /var/lib/libvirt/images/windows-server-2025-base.qcow2
sudo qemu-img check /var/lib/libvirt/images/windows-server-2025-base.qcow2
```

## Reglas importantes

- **Nunca apagar la base con `virsh destroy`**: un apagado sucio dañó la caché de .NET
  (error `0x80070570` en `ConvertFrom-Json`) y rompió todos los módulos de Ansible para Windows.
- La base no se modifica nunca desde la VM de trabajo: OpenTofu crea un overlay
  (`backing_store`) sobre ella. Antes de tocarla, hacer copia: `cp --sparse=always`.
- La IP usa máscara /20 por el diseño original; la red libvirt es /16. Funciona porque
  el tráfico entre sedes pasa por la puerta de enlace `10.10.0.1`.
- WinRM sobre HTTP con Basic es un compromiso solo para laboratorio (ver ADR).

## Verificación

```bash
ansible -i configuracion/inventories/hosts.ini windows -m ansible.windows.win_ping --vault-password-file ~/.vault-pass
```
