# Prueba de carga del portal (U2)

```bash
make carga
```

- Usa `k6` local si está instalado; si no, el contenedor `grafana/k6`.
- Instalar k6 (binario oficial de GitHub):
  ```bash
  cd /tmp && curl -fsSL "$(curl -fsSL https://api.github.com/repos/grafana/k6/releases/latest \
    | grep -o 'https://[^"]*linux-amd64.tar.gz')" | tar xz && sudo install k6-*/k6 /usr/local/bin/ && k6 version
  ```
- Escalones de 10, 25, 50, 100 y 150 usuarios virtuales, 1 min cada uno (unos 8 min en total).
- Umbral de capacidad: p95 < 800 ms y errores < 1 %.
- Resultados en `pruebas/resultados/` (no se suben a Git):
  - `reporte-<fecha>.html`: tablero de k6 con gráficas de latencia, peticiones/s y usuarios.
  - `resumen-<fecha>.json`: métricas finales para el informe.

Mientras corre, en Zabbix: **Monitoring → Hosts → nube-app01 → Graphs** (CPU, memoria, red).
Anota la hora de inicio y fin para recortar las gráficas a esa ventana.
