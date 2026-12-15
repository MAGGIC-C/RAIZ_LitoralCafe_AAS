# AAS_LitoralCafe_Systems
Infraestructura de computo de la empresa ficticia "Litoral Cafe"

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
