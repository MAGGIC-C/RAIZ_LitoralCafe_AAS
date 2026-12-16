// Prueba de carga del portal de trazabilidad (U2).
// Escalones de usuarios virtuales para encontrar el umbral de capacidad.
//   make carga                      (usa el FQDN de Azure del estado de OpenTofu)
//   make carga URL=https://otro-host LOTE=LOTE-001
import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend } from 'k6/metrics';

const URL = __ENV.URL;
const LOTE = __ENV.LOTE || 'LOTE-001';

const errores = new Rate('errores');
const tSalud = new Trend('t_health', true);
const tConsulta = new Trend('t_trazabilidad', true);

export const options = {
  // 5 escalones de 1 min: la línea base es el último escalón que cumple los umbrales
  stages: [
    { duration: '30s', target: 10 },
    { duration: '1m', target: 10 },
    { duration: '30s', target: 25 },
    { duration: '1m', target: 25 },
    { duration: '30s', target: 50 },
    { duration: '1m', target: 50 },
    { duration: '30s', target: 100 },
    { duration: '1m', target: 100 },
    { duration: '30s', target: 150 },
    { duration: '1m', target: 150 },
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    // Umbral de capacidad acordado: 95% de las peticiones bajo 800 ms y menos de 1% de errores
    http_req_duration: ['p(95)<800'],
    errores: ['rate<0.01'],
  },
};

export default function () {
  const r1 = http.get(`${URL}/health`, { tags: { endpoint: 'health' } });
  tSalud.add(r1.timings.duration);
  errores.add(!check(r1, { 'health 200': (r) => r.status === 200 }));

  // Consulta pública del importador: toca la base de datos
  const r2 = http.get(`${URL}/trazabilidad/${LOTE}`, { tags: { endpoint: 'trazabilidad' } });
  tConsulta.add(r2.timings.duration);
  errores.add(!check(r2, { 'trazabilidad responde': (r) => r.status === 200 || r.status === 404 }));

  sleep(1);
}
