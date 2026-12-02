# API REST · estudios clínicos con sede en México

CRUD con FastAPI sobre las 25 tablas del esquema normalizado `ensayos` (base `ensayos_mx`). La documentación completa
(rutas, errores y ejemplos) está en la [sección 7 del README principal](../README.md#7-api-rest-con-fastapi-etapa-5).

```bash
python -m venv .venv && source .venv/bin/activate      # Windows: .venv\Scripts\activate
pip install -r requirements.txt
export PGHOST=localhost PGPORT=5423 PGUSER=postgres PGPASSWORD=password PGDATABASE=ensayos_mx
uvicorn app.main:app --reload --port 8000              # http://localhost:8000/docs
pytest                                                  # 11 pruebas contra la base
```

| Archivo | Contenido |
| --- | --- |
| `app/tablas.py` | Especificación de las 25 tablas (columnas, tipos, NULL, identidad, llave, dominios), espejo del DDL |
| `app/crud.py` | Fábrica que genera, para cada tabla, los modelos de Pydantic y las rutas `GET`/`POST`/`PUT`/`PATCH`/`DELETE` |
| `app/routers/consultas.py` | Detalle de un estudio con todas sus listas, vistas de análisis y bitácora de auditoría |
| `app/main.py` | Aplicación, ciclo de vida del pool y traducción de errores de PostgreSQL a HTTP (409/422) |
| `app/db.py`, `app/config.py` | Pool de conexiones psycopg 3 (una transacción por petición) y variables de entorno |
| `tests/test_api.py` | Pruebas de extremo a extremo con `TestClient` |
