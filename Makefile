# ============================================================
# Proyecto RAÍZ — Grupo Litoral Café
# Punto de entrada único (ADR-013)
# ============================================================

SHELL := /bin/bash

LIBVIRT_DIR := aprovisionamiento/libvirt
AZURE_DIR   := aprovisionamiento/azure
ANSIBLE_DIR := configuracion

# Variables de backend para OpenTofu (ADR-012).
# Se pasan por entorno: make init RG=... SA=... CONTAINER=...
RG          ?= raiz-rg
SA          ?= raizstorage
CONTAINER   ?= tfstate
BACKEND_KEY ?= raiz.tfstate

# Backend local por defecto si no se define uno remoto
BACKEND_OPTS ?=

# Azure: AZURE=0 omite crear recursos en la nube (trabajo solo on-premise)
AZURE ?= 1
# El ID de suscripción sale de 'az login' (no se guarda en el repo)
export ARM_SUBSCRIPTION_ID ?= $(shell az account show --query id -o tsv 2>/dev/null)

# IP publica del operador para la regla SSH de Azure
MI_IP := $(shell curl -fsS4 --max-time 5 https://api.ipify.org 2>/dev/null)
ifneq ($(MI_IP),)
export TF_VAR_admin_cidr ?= $(MI_IP)/32
endif

# Archivo de contraseña del vault (fuera del repo)
VAULT_PASS_FILE ?= $(HOME)/.vault-pass

# Opciones de Ansible: si existe el archivo de vault, se usa;
# si no, se pide la contraseña interactivamente.
ANSIBLE_VAULT_OPTS ?= $(shell test -f $(VAULT_PASS_FILE) && echo "--vault-password-file $(VAULT_PASS_FILE)" || echo "--ask-vault-pass")

.PHONY: help all prepare init plan apply destroy validate check fmt ansible-ping clean respaldo-portal restaurar-portal respaldos-blob carga configurar romper reconstruir

help: ## Muestra esta ayuda
	@echo "Proyecto RAÍZ — objetivos disponibles:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

all: ## Construye todo desde cero (prepare + init + apply)
	$(MAKE) prepare
	$(MAKE) init
	$(MAKE) apply

prepare: ## Prepara el anfitrión (paquetes, imagen, libvirt, llaves, Ansible). Idempotente
	bash scripts/preparar-anfitrion.sh

init: ## Inicializa OpenTofu (libvirt + azure) y descarga providers
	cd $(LIBVIRT_DIR) && tofu init $(BACKEND_OPTS)
	cd $(AZURE_DIR)   && tofu init $(BACKEND_OPTS)
	ansible-galaxy collection install -r $(ANSIBLE_DIR)/requirements.yml

fmt: ## Formatea archivos .tf
	cd $(LIBVIRT_DIR) && tofu fmt -recursive
	cd $(AZURE_DIR)   && tofu fmt -recursive

validate: ## Valida sintaxis de OpenTofu, Ansible y Docker Compose
	cd $(LIBVIRT_DIR) && tofu validate
	cd $(AZURE_DIR)   && tofu validate
	ansible-lint $(ANSIBLE_DIR) || true
	@if [ -d contenedores ] && ls contenedores/*.yml >/dev/null 2>&1; then \
		docker compose -f contenedores/docker-compose.yml config >/dev/null && echo "compose OK"; \
	fi

plan: ## Muestra el plan de OpenTofu (no crea nada)
	cd $(LIBVIRT_DIR) && tofu plan
	cd $(AZURE_DIR)   && tofu plan

apply: ## Crea toda la infraestructura (VM on-premise + Azure + Ansible)
	@echo "==> Aprovisionando libvirt (VM on-premise)..."
	cd $(LIBVIRT_DIR) && tofu apply -auto-approve
	@if [ "$(AZURE)" = "1" ]; then \
		echo "==> Aprovisionando Azure..."; \
		cd $(AZURE_DIR) && tofu apply -auto-approve; \
	else echo "==> Azure omitido (AZURE=0)"; fi
	@echo "==> Configurando con Ansible..."
	ansible-playbook -i $(ANSIBLE_DIR)/inventories/hosts.ini $(ANSIBLE_DIR)/playbooks/site.yml $(ANSIBLE_VAULT_OPTS)
	@if [ "$(AZURE)" = "1" ]; then \
		echo "==> Portal, VPN y respaldos en Azure..."; \
		ansible-playbook -i $(ANSIBLE_DIR)/inventories/hosts.ini $(ANSIBLE_DIR)/playbooks/nube.yml $(ANSIBLE_VAULT_OPTS); \
	fi

respaldo-portal: ## Ejecuta un respaldo del portal ahora (NAS + Blob)
	ansible -i $(ANSIBLE_DIR)/inventories/hosts.ini nube -b -m ansible.builtin.command -a /usr/local/bin/portal-backup.sh $(ANSIBLE_VAULT_OPTS)

respaldos-blob: ## Lista los respaldos del portal en Azure Blob
	az storage blob list --auth-mode key -c respaldos -o table \
		--account-name $$(tofu -chdir=$(AZURE_DIR) output -raw cuenta_respaldos) \
		--query "[].{archivo:name, bytes:properties.contentLength, fecha:properties.lastModified}"

restaurar-portal: ## Restaura la base del portal desde el NAS (ARCHIVO=... opcional)
	ansible-playbook -i $(ANSIBLE_DIR)/inventories/hosts.ini $(ANSIBLE_DIR)/playbooks/restaurar-portal.yml $(ANSIBLE_VAULT_OPTS)

carga: ## Prueba de carga del portal con k6 (URL=... LOTE=... opcionales)
	@mkdir -p pruebas/resultados
	@URL=$${URL:-https://$$(tofu -chdir=$(AZURE_DIR) output -raw fqdn)}; F=$$(date +%Y%m%d-%H%M); \
	export URL LOTE=$${LOTE:-LOTE-001} K6_WEB_DASHBOARD=true; \
	echo "==> Carga contra $$URL — inicio $$(date +%H:%M:%S) (anota la hora para Zabbix)"; \
	if command -v k6 >/dev/null; then \
		K6_WEB_DASHBOARD_EXPORT=pruebas/resultados/reporte-$$F.html \
		k6 run --summary-export pruebas/resultados/resumen-$$F.json pruebas/carga/portal.js; \
	elif command -v docker >/dev/null; then \
		docker run --rm -u $$(id -u):$$(id -g) -v $$PWD/pruebas:/pruebas \
			-e URL -e LOTE -e K6_WEB_DASHBOARD -e K6_WEB_DASHBOARD_EXPORT=/pruebas/resultados/reporte-$$F.html \
			grafana/k6 run --summary-export /pruebas/resultados/resumen-$$F.json /pruebas/carga/portal.js; \
	else echo "Falta k6: ver pruebas/carga/README.md"; exit 1; fi; \
	echo "==> Fin $$(date +%H:%M:%S). Reporte: pruebas/resultados/reporte-$$F.html"

configurar: ## Solo Ansible (sin OpenTofu): reconfigura servicios y contenedores
	ansible-playbook -i $(ANSIBLE_DIR)/inventories/hosts.ini $(ANSIBLE_DIR)/playbooks/site.yml $(ANSIBLE_VAULT_OPTS)
	@if [ "$(AZURE)" = "1" ]; then \
		ansible-playbook -i $(ANSIBLE_DIR)/inventories/hosts.ini $(ANSIBLE_DIR)/playbooks/nube.yml $(ANSIBLE_VAULT_OPTS); \
	fi

romper: ## Simulacro: rompe un componente a propósito (C=idp|correo|nas|vm-coa|nube|...)
	@bash scripts/simulacro.sh $(C)

reconstruir: ## Simulacro: recrea lo que falte (OpenTofu + Ansible) y mide el RTO
	@inicio=$$(date +%s); echo "==> Reconstrucción iniciada $$(date +%H:%M:%S)"; \
	$(MAKE) --no-print-directory apply; \
	fin=$$(date +%s); t=$$((fin - inicio)); \
	echo "==> RTO medido: $$((t / 60)) min $$((t % 60)) s  (fin $$(date +%H:%M:%S))"

destroy: ## Destruye toda la infraestructura (pide confirmación; FORCE=1 la omite)
	@if [ "$(FORCE)" != "1" ]; then \
		read -p "Esto DESTRUIRÁ toda la infraestructura. ¿Continuar? [s/N] " ans; \
		[ "$$ans" = "s" ] || [ "$$ans" = "S" ] || { echo "Cancelado."; exit 1; }; \
	fi
	@if [ -f $(AZURE_DIR)/terraform.tfstate ]; then \
		cd $(AZURE_DIR) && tofu destroy -auto-approve; \
	else echo "==> Sin estado de Azure: nada que destruir"; fi
	cd $(LIBVIRT_DIR) && tofu destroy -auto-approve

check: ## Verifica estado sin aplicar cambios
	cd $(LIBVIRT_DIR) && tofu plan -detailed-exitcode; echo "libvirt exit: $$?"
	cd $(AZURE_DIR)   && tofu plan -detailed-exitcode; echo "azure exit: $$?"

ansible-ping: ## Prueba conectividad Ansible contra todos los hosts
	ansible -i $(ANSIBLE_DIR)/inventories/hosts.ini debian -m ping $(ANSIBLE_VAULT_OPTS)
	ansible -i $(ANSIBLE_DIR)/inventories/hosts.ini windows -m ansible.windows.win_ping $(ANSIBLE_VAULT_OPTS)

clean: ## Limpia archivos temporales de OpenTofu
	rm -rf $(LIBVIRT_DIR)/.terraform $(AZURE_DIR)/.terraform
