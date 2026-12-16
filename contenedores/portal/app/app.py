"""Portal de trazabilidad de lotes — Litoral Café (Proyecto RAÍZ, U7).

Basado en el app.py del equipo. Agrega:
- Inicio de sesión único con Keycloak (OIDC, realm litoralcafe).
- Responsable de captura de cada lote (requisito del importador, Ficha 2).
- Consulta pública de un lote por código para el importador (/trazabilidad/<codigo>).
"""
import os
import time
from functools import wraps
from urllib.parse import urlencode

import psycopg2
from psycopg2.extras import RealDictCursor
from authlib.integrations.flask_client import OAuth
from flask import Flask, request, redirect, url_for, render_template_string, session, abort
from werkzeug.middleware.proxy_fix import ProxyFix

app = Flask(__name__)
app.secret_key = os.environ["SECRET_KEY"]
app.wsgi_app = ProxyFix(app.wsgi_app, x_proto=1, x_host=1)
app.config.update(SESSION_COOKIE_SECURE=True, SESSION_COOKIE_HTTPONLY=True, SESSION_COOKIE_SAMESITE="Lax")

DATABASE_URL = os.environ["DATABASE_URL"]
OIDC_ISSUER = os.environ["OIDC_ISSUER"]

oauth = OAuth(app)
oauth.register(
    "keycloak",
    client_id=os.environ["OIDC_CLIENT_ID"],
    client_secret=os.environ["OIDC_CLIENT_SECRET"],
    server_metadata_url=f"{OIDC_ISSUER}/.well-known/openid-configuration",
    client_kwargs={"scope": "openid profile email"},
)

SCHEMA = """
CREATE TABLE IF NOT EXISTS lotes (
    id SERIAL PRIMARY KEY,
    codigo TEXT NOT NULL UNIQUE,
    producto TEXT NOT NULL,
    sede TEXT NOT NULL,
    cantidad INTEGER NOT NULL,
    fecha_produccion DATE NOT NULL,
    estado TEXT NOT NULL DEFAULT 'en_produccion'
);
ALTER TABLE lotes ADD COLUMN IF NOT EXISTS responsable TEXT;
ALTER TABLE lotes ADD COLUMN IF NOT EXISTS capturado TIMESTAMPTZ DEFAULT now();
"""


def db():
    return psycopg2.connect(DATABASE_URL)


def init_db():
    for _ in range(30):
        try:
            with db() as conn, conn.cursor() as cur:
                cur.execute(SCHEMA)
            return
        except psycopg2.OperationalError:
            time.sleep(2)
    raise RuntimeError("No se pudo conectar a la base de datos")


init_db()


def login_required(f):
    @wraps(f)
    def wrapper(*args, **kwargs):
        if "user" not in session:
            return redirect(url_for("login", next=request.path))
        return f(*args, **kwargs)
    return wrapper


HTML = """
<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <title>Portal de Trazabilidad — Litoral Café</title>
  <style>
    body{font-family:system-ui,sans-serif;max-width:960px;margin:2rem auto;padding:0 1rem;}
    header{display:flex;justify-content:space-between;align-items:center;}
    table{width:100%;border-collapse:collapse;margin-top:1rem;}
    th,td{border:1px solid #ccc;padding:.5rem;text-align:left;}
    th{background:#f5f5f5;}
    form.lote{display:grid;grid-template-columns:repeat(3,1fr);gap:.5rem;margin-bottom:1rem;}
    input,select,button{padding:.4rem;}
    .badge{display:inline-block;padding:2px 6px;border-radius:4px;font-size:.85em;}
    .ok{background:#d4edda;} .warn{background:#fff3cd;}
  </style>
</head>
<body>
  <header>
    <h1>Portal de Trazabilidad — Litoral Café</h1>
    <div>{{ user.get('preferred_username') }} · <a href="{{ url_for('logout') }}">Salir</a></div>
  </header>
  <p>Instancia en Azure · sesión única con Keycloak · <a href="/health">/health</a></p>

  <h2>Registrar lote</h2>
  <form class="lote" method="post" action="{{ url_for('crear_lote') }}">
    <input name="codigo" placeholder="Código (LOTE-001)" required>
    <input name="producto" placeholder="Producto (Café Oro)" required>
    <select name="sede">
      <option>Xalapa</option><option>Coatepec</option>
      <option>Huatusco</option><option>Cordoba</option>
    </select>
    <input name="cantidad" type="number" min="1" placeholder="Cantidad (kg)" required>
    <input name="fecha_produccion" type="date" required>
    <select name="estado">
      <option value="en_produccion">en_produccion</option>
      <option value="listo">listo</option>
      <option value="exportado">exportado</option>
    </select>
    <button type="submit">Guardar</button>
  </form>

  <h2>Lotes registrados</h2>
  <table>
    <thead><tr>
      <th>Código</th><th>Producto</th><th>Sede</th><th>Cantidad</th>
      <th>Fecha</th><th>Estado</th><th>Responsable</th>
    </tr></thead>
    <tbody>
    {% for l in lotes %}
      <tr>
        <td><a href="{{ url_for('trazabilidad', codigo=l.codigo) }}">{{ l.codigo }}</a></td>
        <td>{{ l.producto }}</td><td>{{ l.sede }}</td><td>{{ l.cantidad }}</td>
        <td>{{ l.fecha_produccion }}</td>
        <td><span class="badge {{ 'ok' if l.estado=='exportado' else 'warn' if l.estado=='listo' else '' }}">{{ l.estado }}</span></td>
        <td>{{ l.responsable or '' }}</td>
      </tr>
    {% else %}
      <tr><td colspan="7">Sin lotes registrados</td></tr>
    {% endfor %}
    </tbody>
  </table>
</body>
</html>
"""


@app.route("/health")
def health():
    try:
        with db() as conn, conn.cursor() as cur:
            cur.execute("SELECT 1")
        return {"status": "ok", "db": "ok"}, 200
    except Exception:
        return {"status": "error", "db": "error"}, 500


@app.route("/login")
def login():
    session["next"] = request.args.get("next", "/")
    return oauth.keycloak.authorize_redirect(url_for("callback", _external=True))


@app.route("/callback")
def callback():
    token = oauth.keycloak.authorize_access_token()
    session["user"] = token["userinfo"]
    session["id_token"] = token.get("id_token")
    return redirect(session.pop("next", "/"))


@app.route("/logout")
def logout():
    id_token = session.get("id_token")
    session.clear()
    meta = oauth.keycloak.load_server_metadata()
    params = {"post_logout_redirect_uri": url_for("index", _external=True), "client_id": os.environ["OIDC_CLIENT_ID"]}
    if id_token:
        params["id_token_hint"] = id_token
    return redirect(f"{meta['end_session_endpoint']}?{urlencode(params)}")


@app.route("/")
@login_required
def index():
    with db() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute("SELECT * FROM lotes ORDER BY id DESC LIMIT 100")
        lotes = cur.fetchall()
    return render_template_string(HTML, lotes=lotes, user=session["user"])


@app.route("/lotes", methods=["POST"])
@login_required
def crear_lote():
    d = request.form
    with db() as conn, conn.cursor() as cur:
        cur.execute(
            """INSERT INTO lotes (codigo, producto, sede, cantidad, fecha_produccion, estado, responsable)
               VALUES (%s, %s, %s, %s, %s, %s, %s)""",
            (d["codigo"], d["producto"], d["sede"], int(d["cantidad"]),
             d["fecha_produccion"], d["estado"], session["user"].get("preferred_username")),
        )
    return redirect(url_for("index"))


@app.route("/trazabilidad/<codigo>")
def trazabilidad(codigo):
    """Consulta pública de solo lectura para el importador."""
    with db() as conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            """SELECT codigo, producto, sede, cantidad, fecha_produccion, estado, responsable
               FROM lotes WHERE codigo = %s""", (codigo,))
        lote = cur.fetchone()
    if not lote:
        abort(404)
    lote["fecha_produccion"] = lote["fecha_produccion"].isoformat()
    return lote
