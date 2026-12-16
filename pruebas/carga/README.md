# Prueba de carga del portal (U2)

```bash
make carga
```

- Corre k6 en un contenedor (`grafana/k6`) contra `https://<fqdn-de-azure>`.
- Escalones de 10, 25, 50, 100 y 150 usuarios virtuales, 1 min cada uno (unos 8 min en total).
- Umbral de capacidad: p95 < 800 ms y errores < 1 %.
- Resultados en `pruebas/resultados/` (no se suben a Git):
  - `reporte-<fecha>.html`: tablero de k6 con gráficas de latencia, peticiones/s y usuarios.
  - `resumen-<fecha>.json`: métricas finales para el informe.

Mientras corre, en Zabbix: **Monitoring → Hosts → nube-app01 → Graphs** (CPU, memoria, red).
Anota la hora de inicio y fin para recortar las gráficas a esa ventana.
