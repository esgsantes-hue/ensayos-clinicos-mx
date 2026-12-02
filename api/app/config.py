"""Configuración de la API a partir de variables de entorno."""
from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Config:
    host: str = os.getenv("PGHOST", "localhost")
    puerto: str = os.getenv("PGPORT", "5423")
    usuario: str = os.getenv("PGUSER", "postgres")
    contrasena: str = os.getenv("PGPASSWORD", "password")
    base: str = os.getenv("PGDATABASE", "ensayos_mx")
    pool_min: int = int(os.getenv("API_POOL_MIN", "1"))
    pool_max: int = int(os.getenv("API_POOL_MAX", "10"))

    @property
    def conninfo(self) -> str:
        # DATABASE_URL tiene prioridad si existe (p. ej. postgresql://u:p@host:5432/bd)
        return os.getenv("DATABASE_URL") or (
            f"host={self.host} port={self.puerto} user={self.usuario} "
            f"password={self.contrasena} dbname={self.base}"
        )


config = Config()
