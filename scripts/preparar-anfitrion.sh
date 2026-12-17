#!/usr/bin/env bash
# Prepara el anfitrión (Debian 13) para ejecutar el proyecto RAÍZ.
# Idempotente: se puede correr varias veces. No contiene secretos.
# Uso: scripts/preparar-anfitrion.sh [--verificar] [--forzar-imagen]
#   --verificar      solo comprueba, no cambia nada
#   --forzar-imagen  vuelve a descargar la imagen base de Debian 13
set -euo pipefail

IMAGEN_URL_BASE="${IMAGEN_URL_BASE:-https://cloud.debian.org/images/cloud/trixie/latest}"
IMAGEN_NOMBRE="${IMAGEN_NOMBRE:-debian-13-genericcloud-amd64.qcow2}"
POOL_DIR="${POOL_DIR:-/var/lib/libvirt/images}"
LLAVE_SSH="${LLAVE_SSH:-$HOME/.ssh/raiz_lab}"
LIBVIRT_URI="qemu:///system"
APPARMOR_OVERRIDE="/etc/apparmor.d/abstractions/libvirt-qemu.d/override"

SOLO_VERIFICAR=0
FORZAR_IMAGEN=0
for arg in "$@"; do
  case "$arg" in
    --verificar) SOLO_VERIFICAR=1 ;;
    --forzar-imagen) FORZAR_IMAGEN=1 ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $arg" >&2; exit 2 ;;
  esac
done

PENDIENTES=0
RELOGIN=0
TMP=""

ok()      { echo "[ OK  ] $*"; }
hecho()   { echo "[HECHO] $*"; }
aviso()   { echo "[AVISO] $*"; }
falta()   { echo "[FALTA] $*"; PENDIENTES=$((PENDIENTES + 1)); }
limpiar() { if [ -n "$TMP" ]; then rm -rf "$TMP"; fi; }
trap limpiar EXIT

if [ "$(id -u)" -eq 0 ]; then
  echo "Ejecútalo como tu usuario normal (usa sudo cuando lo necesite), no como root." >&2
  exit 2
fi
SUDO="sudo"

virsh_sys() { $SUDO virsh -c "$LIBVIRT_URI" "$@"; }

# --- 1. Sistema operativo -------------------------------------------------
. /etc/os-release
if [ "${ID:-}" = "debian" ] && [ "${VERSION_ID:-}" = "13" ]; then
  ok "Debian 13"
else
  aviso "Probado solo en Debian 13 (detectado: ${PRETTY_NAME:-desconocido})"
fi

# --- 2. Paquetes ---------------------------------------------------------
PAQUETES=(qemu-system-x86 libvirt-daemon-system libvirt-clients make git curl openssh-client ovmf gnupg python3-winrm ansible-lint)
faltan=()
for p in "${PAQUETES[@]}"; do
  dpkg -s "$p" >/dev/null 2>&1 || faltan+=("$p")
done
if [ "${#faltan[@]}" -eq 0 ]; then
  ok "Paquetes base instalados"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "Paquetes sin instalar: ${faltan[*]}"
else
  $SUDO apt-get install -y "${faltan[@]}"
  hecho "Paquetes instalados: ${faltan[*]}"
fi

if command -v ansible-playbook >/dev/null 2>&1; then
  ok "Ansible: $(ansible --version | head -n1)"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "Ansible no está instalado (sudo apt install ansible-core)"
else
  $SUDO apt-get install -y ansible-core
  hecho "Ansible instalado"
fi

if command -v tofu >/dev/null 2>&1; then
  ok "OpenTofu: $(tofu version | head -n1)"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "OpenTofu no está instalado"
else
  TOFU_VER="${TOFU_VER:-1.13.11}"
  TMP="$(mktemp -d)"
  echo "Instalando OpenTofu ${TOFU_VER}..."
  if command -v curl >/dev/null 2>&1 && command -v gpg >/dev/null 2>&1; then
    curl -fsSL "https://get.opentofu.org/opentofu.gpg" -o "$TMP/opentofu.gpg"
    curl -fsSL "https://get.opentofu.org/opentofu-repo.gpg" -o "$TMP/opentofu-repo.gpg"
    curl -fsSL "https://github.com/opentofu/opentofu/releases/download/v${TOFU_VER}/tofu_${TOFU_VER}_linux_amd64.tar.gz" -o "$TMP/tofu.tar.gz"
    curl -fsSL "https://github.com/opentofu/opentofu/releases/download/v${TOFU_VER}/tofu_${TOFU_VER}_SHA256SUMS" -o "$TMP/SHA256SUMS"
    ( cd "$TMP" && sha256sum -c --ignore-missing SHA256SUMS )
    tar -xzf "$TMP/tofu.tar.gz" -C "$TMP"
    $SUDO install -m 0755 "$TMP/tofu" /usr/local/bin/tofu
    hecho "OpenTofu ${TOFU_VER} instalado en /usr/local/bin/tofu"
  else
    falta "No se puede instalar OpenTofu: faltan curl o gpg"
  fi
fi

# --- 3. KVM y grupos -----------------------------------------------------
if [ -c /dev/kvm ]; then
  ok "/dev/kvm existe"
else
  falta "/dev/kvm no existe: activa la virtualización (VT-x/AMD-V) en el BIOS o ejecuta 'sudo modprobe kvm_intel' (o kvm_amd)"
fi

miembro_db() { getent group "$1" | awk -F: '{print $4}' | tr ',' '\n' | grep -qx "$USER"; }
en_sesion()  { id -nG | tr ' ' '\n' | grep -qx "$1"; }
for g in libvirt kvm; do
  if ! getent group "$g" >/dev/null 2>&1; then
    falta "El grupo $g no existe todavía (instala los paquetes de libvirt)"
  elif miembro_db "$g"; then
    if en_sesion "$g"; then
      ok "Usuario en el grupo $g"
    else
      aviso "Estás en el grupo $g pero esta sesión aún no lo ve: cierra sesión y vuelve a entrar"
      RELOGIN=1
    fi
  elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
    falta "Usuario no está en el grupo $g"
  else
    $SUDO usermod -aG "$g" "$USER"
    hecho "Usuario agregado al grupo $g"
    RELOGIN=1
  fi
done

# --- 4. libvirt y pool de almacenamiento ---------------------------------
if virsh_sys version >/dev/null 2>&1; then
  ok "libvirt responde en $LIBVIRT_URI"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "libvirt no responde en $LIBVIRT_URI"
else
  $SUDO systemctl enable --now libvirtd
  hecho "libvirtd habilitado"
fi

if virsh_sys pool-list --name 2>/dev/null | grep -qx default; then
  ok "Pool 'default' activo"
elif virsh_sys pool-list --all --name 2>/dev/null | grep -qx default; then
  if [ "$SOLO_VERIFICAR" -eq 1 ]; then
    falta "Pool 'default' existe pero está inactivo"
  else
    virsh_sys pool-start default
    virsh_sys pool-autostart default
    hecho "Pool 'default' iniciado"
  fi
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "No existe el pool 'default'"
else
  virsh_sys pool-define-as default dir --target "$POOL_DIR"
  virsh_sys pool-build default
  virsh_sys pool-start default
  virsh_sys pool-autostart default
  hecho "Pool 'default' creado en $POOL_DIR"
fi

# --- 5. Imagen base de Debian 13 -----------------------------------------
DEST="$POOL_DIR/$IMAGEN_NOMBRE"
# OpenTofu (provider libvirt) abre la imagen con el usuario del operador para
# subirla al pool, así que debe ser legible por todos (es una imagen pública).
if $SUDO test -f "$DEST" && [ "$FORZAR_IMAGEN" -eq 0 ]; then
  if [ -r "$DEST" ]; then
    ok "Imagen base presente: $DEST"
  elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
    falta "Imagen base presente pero tu usuario no puede leerla: $DEST"
  else
    $SUDO chmod 0644 "$DEST"
    hecho "Permisos de la imagen base corregidos (0644): $DEST"
  fi
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "Falta la imagen base: $DEST"
else
  TMP="$(mktemp -d)"
  curl -fL --silent --show-error -o "$TMP/SHA512SUMS" "$IMAGEN_URL_BASE/SHA512SUMS"
  curl -fL --show-error -o "$TMP/$IMAGEN_NOMBRE" "$IMAGEN_URL_BASE/$IMAGEN_NOMBRE"
  ( cd "$TMP" && sha512sum -c --ignore-missing SHA512SUMS )
  $SUDO install -o root -g libvirt-qemu -m 0644 "$TMP/$IMAGEN_NOMBRE" "$DEST"
  hecho "Imagen verificada e instalada en $DEST"
fi

# --- 5b. Imagen base de Windows y ISO -------------------------------------
WIN_BASE="$POOL_DIR/windows-server-2025-base.qcow2"
WIN_ISO="$POOL_DIR/WindowsServer2025.iso"

if $SUDO test -f "$WIN_BASE"; then
  ok "Imagen base de Windows presente: $WIN_BASE"
else
  # No se puede descargar automáticamente (Drive pide navegador): se copia a mano.
  # En --verificar cuenta como pendiente; en la preparación solo avisa para no abortar 'make prepare'.
  MSG_WIN="Falta la imagen base de Windows: $WIN_BASE (descárgala de https://drive.google.com/drive/folders/1IlF5KMPSiZ4QncfRgXhbXrSn0iFwJCp3 y cópiala con: sudo install -o root -g libvirt-qemu -m 0640 <archivo> $WIN_BASE). 'make apply' la necesita"
  if [ "$SOLO_VERIFICAR" -eq 1 ]; then falta "$MSG_WIN"; else aviso "$MSG_WIN"; fi
fi

if $SUDO test -f "$WIN_ISO"; then
  ok "ISO de Windows presente: $WIN_ISO"
else
  aviso "Falta el ISO de Windows en $WIN_ISO (descárgalo de Microsoft Evaluation Center si necesitas reinstalar)"
fi

# --- 6. AppArmor: permitir a QEMU usar el pool ---------------------------
LINEA_AA="$POOL_DIR/** rwk,"
if $SUDO grep -qxF "$LINEA_AA" "$APPARMOR_OVERRIDE" 2>/dev/null; then
  ok "Override de AppArmor presente"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "Falta el override de AppArmor ($APPARMOR_OVERRIDE)"
else
  $SUDO mkdir -p "$(dirname "$APPARMOR_OVERRIDE")"
  printf '%s\n' "$LINEA_AA" | $SUDO tee "$APPARMOR_OVERRIDE" >/dev/null
  $SUDO systemctl reload apparmor || aviso "No se pudo recargar AppArmor"
  $SUDO systemctl restart libvirtd
  hecho "Override de AppArmor aplicado"
fi

# --- 7. Llave SSH del laboratorio ----------------------------------------
if [ -f "$LLAVE_SSH" ] && [ -f "$LLAVE_SSH.pub" ]; then
  ok "Llave SSH del laboratorio: $LLAVE_SSH"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "Falta la llave SSH del laboratorio: $LLAVE_SSH"
else
  mkdir -p "$(dirname "$LLAVE_SSH")"
  chmod 700 "$(dirname "$LLAVE_SSH")"
  if [ -f "$LLAVE_SSH" ]; then
    ssh-keygen -y -f "$LLAVE_SSH" > "$LLAVE_SSH.pub"
    hecho "Llave pública regenerada desde la privada"
  else
    ssh-keygen -q -t ed25519 -f "$LLAVE_SSH" -C "raiz-lab" -N ""
    hecho "Llave SSH del laboratorio creada: $LLAVE_SSH"
  fi
fi

MARCA="# >>> raiz-lab (generado por preparar-anfitrion.sh) >>>"
SSH_CONFIG="$HOME/.ssh/config"
if grep -qF "$MARCA" "$SSH_CONFIG" 2>/dev/null; then
  ok "Configuración SSH para 10.10.* presente"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "Falta el bloque 'Host 10.10.*' en $SSH_CONFIG"
else
  mkdir -p "$HOME/.ssh"
  {
    printf '\n%s\n' "$MARCA"
    printf 'Host 10.10.*\n'
    printf '    User debian\n'
    printf '    IdentityFile %s\n' "$LLAVE_SSH"
    printf '    IdentitiesOnly yes\n'
    printf '    StrictHostKeyChecking no\n'
    printf '    UserKnownHostsFile /dev/null\n'
    printf '    LogLevel ERROR\n'
    printf '# <<< raiz-lab <<<\n'
  } >> "$SSH_CONFIG"
  chmod 600 "$SSH_CONFIG"
  hecho "Bloque SSH para 10.10.* agregado (solo laboratorio: no verifica huellas)"
fi

# --- Nombres del laboratorio en el anfitrión -----------------------------
# El navegador del operador debe resolver el IdP para el inicio de sesión único.
LINEA_HOSTS="10.10.1.10 idp.lab.litoralcafe.mx mon.lab.litoralcafe.mx"
if grep -q "idp.lab.litoralcafe.mx" /etc/hosts; then
  ok "/etc/hosts resuelve idp.lab.litoralcafe.mx"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "/etc/hosts no resuelve idp.lab.litoralcafe.mx"
else
  echo "$LINEA_HOSTS  # raiz-lab" | $SUDO tee -a /etc/hosts >/dev/null
  hecho "idp.lab.litoralcafe.mx agregado a /etc/hosts"
fi

# --- k6 para la prueba de carga (make carga) -----------------------------
if command -v k6 >/dev/null; then
  ok "k6 $(k6 version 2>/dev/null | awk '{print $2}')"
elif [ "$SOLO_VERIFICAR" -eq 1 ]; then
  falta "k6 no instalado"
else
  K6_URL=$(curl -fsSL https://api.github.com/repos/grafana/k6/releases/latest | grep -o 'https://[^"]*linux-amd64.tar.gz' | head -1)
  K6_TMP=$(mktemp -d)
  curl -fsSL "$K6_URL" | tar xz -C "$K6_TMP"
  $SUDO install "$K6_TMP"/k6-*/k6 /usr/local/bin/k6
  rm -rf "$K6_TMP"
  hecho "k6 instalado"
fi

# --- Resumen -------------------------------------------------------------
echo
if [ "$RELOGIN" -eq 1 ]; then
  aviso "Cierra sesión y vuelve a entrar para que apliquen los grupos."
fi
if [ "$PENDIENTES" -gt 0 ]; then
  echo "Pendientes: $PENDIENTES"
  exit 1
fi
echo "Anfitrión listo."
