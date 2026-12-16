# AAS_LitoralCafe_Systems
Infraestructura de computo de la empresa ficticia "Litoral Cafe"


## Requisitos para reproducir en otra máquina

1. Host Debian 13 con KVM/libvirt (o VM con virtualización anidada).
2. Ejecutar `make prepare` (instala paquetes, Ansible, libvirt, imagen Debian, AppArmor, llave SSH).
3. OpenTofu instalado (no se instala automáticamente; ver https://opentofu.org/docs/intro/install/).
4. Imagen base de Windows en `/var/lib/libvirt/images/windows-server-2025-base.qcow2`
   (se entrega con el proyecto o se reconstruye desde el ISO).
5. ISO de Windows en `/var/lib/libvirt/images/WindowsServer2025.iso`
   (Microsoft Evaluation Center, 180 días).
6. Contraseña del vault entregada por canal seguro; guardarla en `~/.vault-pass`
   o ejecutar con `--ask-vault-pass`.
7. `make init && make apply`.
8. Para destruir: `make destroy FORCE=1`.

Nota: `make apply` tarda ~10–20 min porque `ad.yml` promueve el dominio
`ad.litoralcafe.mx` desde cero.

# Inicializar (con backend local por defecto)
make init

# Inicializar con backend remoto en Azure (ADR-012)
make init BACKEND_OPTS='-backend-config="resource_group_name=..." -backend-config="storage_account_name=..." -backend-config="container_name=tfstate" -backend-config="key=raiz.tfstate"'

# Ver plan
make plan

# Crear todo
make apply

# Validar
make validate

# Destruir todo
make destroy


Nota importante
El make apply ejecuta primero libvirt y luego Azure. Si alguna VM on-premise necesita WireGuard hacia Azure antes de que Azure exista, puede fallar. Cuando lleguemos a WireGuard, ajustaremos el orden o separaremos apply-libvirt y apply-azure.
