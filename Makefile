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

.PHONY: help prepare init plan apply destroy validate check fmt ansible-deps ansible-ping clean

help: ## Muestra esta ayuda
	@echo "Proyecto RAÍZ — objetivos disponibles:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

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

apply: ## Crea toda la infraestructura (VM on-premise + Azure)
	@echo "==> Aprovisionando libvirt (VM on-premise)..."
	cd $(LIBVIRT_DIR) && tofu apply -auto-approve
	@echo "==> Aprovisionando Azure..."
	cd $(AZURE_DIR) && tofu apply -auto-approve
	@echo "==> Configurando con Ansible..."
	ansible-playbook -i $(ANSIBLE_DIR)/inventories/hosts.ini $(ANSIBLE_DIR)/playbooks/site.yml

destroy: ## Destruye toda la infraestructura (pide confirmación; FORCE=1 la omite)
	@if [ "$(FORCE)" != "1" ]; then \
		read -p "Esto DESTRUIRÁ toda la infraestructura. ¿Continuar? [s/N] " ans; \
		[ "$$ans" = "s" ] || [ "$$ans" = "S" ] || { echo "Cancelado."; exit 1; }; \
	fi
	cd $(AZURE_DIR) && tofu destroy -auto-approve
	cd $(LIBVIRT_DIR) && tofu destroy -auto-approve

check: ## Verifica estado sin aplicar cambios
	cd $(LIBVIRT_DIR) && tofu plan -detailed-exitcode; echo "libvirt exit: $$?"
	cd $(AZURE_DIR)   && tofu plan -detailed-exitcode; echo "azure exit: $$?"

ansible-ping: ## Prueba conectividad Ansible contra todos los hosts
	ansible -i $(ANSIBLE_DIR)/inventories/hosts.ini all -m ping

clean: ## Limpia archivos temporales de OpenTofu
	rm -rf $(LIBVIRT_DIR)/.terraform $(AZURE_DIR)/.terraform
