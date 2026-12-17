"""Create or update the schema as the `admin` role (run as a Kubernetes Job before a rollout).

The app itself connects as `app_rw`, which has no CREATE privilege, so tables
must exist before the app starts. Uses the same models as the app.

    DB_ADMIN_URL=postgresql+psycopg://admin:${DB_ADMIN_PASSWORD}@postgres:5432/shifts python -m db.migrate
"""

import sys
from urllib.parse import quote

from app.config import env
from app.db import Database


def main() -> int:
    url = env("DB_ADMIN_URL") or ""
    if not url:
        print("DB_ADMIN_URL is required", file=sys.stderr)
        return 2
    if "${DB_ADMIN_PASSWORD}" in url:
        password = env("DB_ADMIN_PASSWORD") or ""
        if not password:
            print("DB_ADMIN_PASSWORD(_FILE) is required", file=sys.stderr)
            return 2
        url = url.replace("${DB_ADMIN_PASSWORD}", quote(password, safe=""))
    db = Database(url)
    db.create_schema()
    print("migrate: schema is up to date")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
