# RAÍZ como Código — Litoral Café (AAS)

Infraestructura de cómputo de la empresa ficticia "Litoral Café" — Proyecto RAÍZ.

Repositorio de infraestructura como código con OpenTofu + Ansible + libvirt/KVM.
Crea las 4 VM de las sedes (3 Debian 13 + 1 Windows Server 2025 Core), configura
red única `raiz-lan`, WinRM, SSH, Active Directory (`ad.litoralcafe.mx`, NetBIOS
`LITORAL`) y deja la base para agregar Azure, contenedores y WireGuard.

---

## Requisitos para reproducir en otra máquina

1. **Host Debian 13** con KVM/libvirt (o VM con virtualización anidada).
2. **Conexión a Internet** para descargar paquetes, Ansible, imagen Debian e instalar OpenTofu.
3. Ejecutar **`make prepare`**:
   - Instala paquetes base, Ansible, KVM/libvirt, grupos, pool `default`.
   - Descarga y verifica la imagen base de Debian 13.
   - Aplica el override de AppArmor.
   - Crea la llave SSH `~/.ssh/raiz_lab` y el bloque SSH `Host 10.10.*`.
   - Si OpenTofu no está, lo instala en `/usr/local/bin/tofu`.
4. **Archivos que NO están en Git** (se entregan con el proyecto o se obtienen aparte):
   - `/var/lib/libvirt/images/windows-server-2025-base.qcow2`
     (instalación limpia de Windows Server 2025 Core con IP, WinRM y SSH; sin AD).
     Procedimiento: `scripts/imagen-windows/README.md`.
   - `/var/lib/libvirt/images/WindowsServer2025.iso`
     (Microsoft Evaluation Center, evaluación de 180 días).
5. **Contraseña del vault** (Ansible Vault) entregada por canal seguro.
   - Guardarla en `~/.vault-pass`, o
   - ejecutar `make apply` y escribirla cuando la pida (`--ask-vault-pass`).
6. **Azure** (solo para la parte de nube): `az login` con la cuenta educativa; la región es `westus2`.
   Sin Azure, usa `make apply AZURE=0` y solo se crea el laboratorio local.
7. **`make init && make apply`**.
8. Para destruir todo: **`make destroy FORCE=1`**.

> **Nota:** `make apply` tarda ~10–20 min porque `ad.yml` promueve el dominio
> `ad.litoralcafe.mx` desde cero. Una segunda corrida de `site.yml` debe dar
> `changed=0` (idempotencia).

---

## Comandos principales

```bash
# Preparar el anfitrión (idempotente)
make prepare

# Verificar sin cambiar nada
bash scripts/preparar-anfitrion.sh --verificar

# Inicializar OpenTofu (backend local por defecto)
make init

# Inicializar con backend remoto en Azure (ADR-012)
make init BACKEND_OPTS='-backend-config="resource_group_name=..." -backend-config="storage_account_name=..." -backend-config="container_name=tfstate" -backend-config="key=raiz.tfstate"'

# Ver plan (no crea nada)
make plan

# Crear toda la infraestructura on-premise + configurar con Ansible
make apply

# Solo el laboratorio local, sin crear nada en Azure
make apply AZURE=0

# Validar sintaxis de OpenTofu/Ansible/Compose
make validate

# Probar conectividad Ansible
make ansible-ping

# Destruir toda la infraestructura (pide confirmación; FORCE=1 la omite)
make destroy
make destroy FORCE=1
```

## Estructura del repositorio

```text
RAIZ_LitoralCafe_AAS/
├── aprovisionamiento/
│   ├── libvirt/          # OpenTofu: red raiz-lan, 3 VM Debian, Windows
│   └── azure/            # OpenTofu: VM nube-app01 (westus2)
├── configuracion/
│   ├── inventories/
│   │   ├── hosts.ini
│   │   └── group_vars/
│   │       ├── all/vault.yml   # Ansible Vault (cifrado)
│   │       └── windows.yml     # WinRM, puerto 5985, etc.
│   └── playbooks/
│       ├── site.yml      # Debian + import_playbook ad.yml
│       ├── ad.yml        # AD DS y dominio ad.litoralcafe.mx
│       ├── docker.yml    # pendiente
│       └── wireguard.yml # pendiente
├── contenedores/         # docker-compose (pendiente)
├── docs/                 # ADR, diagramas (pendiente de poblar)
├── pruebas/              # pruebas de carga (pendiente)
├── scripts/
│   ├── preparar-anfitrion.sh
│   ├── hooks/pre-commit        # anti-secretos (git config core.hooksPath scripts/hooks)
│   └── imagen-windows/         # cómo se construye la base de Windows
├── Makefile
└── README.md
```
