# The image of a Superset project of the workspace: Superset's official image (its default, lean variant, by digest,
# given by the builder as SUPERSET_IMAGE) with the one database driver its PostgreSQL needs, which the lean image does
# not carry (Superset's docs ask for such an image of one's own), and the project's settings and scripts in /app/site.
ARG SUPERSET_IMAGE
FROM ${SUPERSET_IMAGE}
USER root
RUN uv pip install --python /app/.venv/bin/python --no-cache psycopg2-binary==2.9.13
COPY superset_config.py create_admin.py shop.py /app/site/
ENV SUPERSET_CONFIG_PATH=/app/site/superset_config.py
USER superset
