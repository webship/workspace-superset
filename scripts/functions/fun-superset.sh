#!/usr/bin/env bash

# Apache Superset for the Webship Workspace: run Superset from its official image in a container of its own, with its
# metadata in a PostgreSQL of its own, and wire the Superset step pack into the testing setup of that project.
#
# Placed by `plugins.sh --install superset` in core/scripts/plugins/superset/functions/, where bootstrap sources it after
# the core's own functions. Everything runs in containers, never on the host: Python is Superset's language, and
# Superset runs in its own image: the official image (its default, lean variant) by digest, with the PostgreSQL driver
# the lean image does not carry and the project's settings (the plugin's superset/ folder, copied into the project).
#
# Its server is the gunicorn command of the image's own start script, run itself under an init: the script runs gunicorn
# from bash without exec, so as the container's first process it ignores a stop (killed after the timeout), and under
# an init gunicorn is killed with it rather than stopped. Run itself, gunicorn takes the stop ("Handling signal: term").
# Before it serves: superset db upgrade, the admin (create_admin.py, the workspace's password), superset init; each is
# safe to run again. No examples are loaded.
#
# Its metadata is in PostgreSQL 17, pinned by digest, the project's own (database superset), its data in a volume named
# after the project: Superset's docs keep SQLite for development, and under gunicorn's threads SQLite answers
# "database is locked". DDEV's db is omitted, so DDEV's own database tools do not reach it; the plugin declares the
# core's database hook instead (webship/workspace#937, core 1.0.42): superset_export_db (pg_dump) and superset_import_db
# (pg_restore, after a check that the dump is whole), which the row's Backup and Restore ask first.
#
# Its pages load a telemetry pixel that SCARF_ANALYTICS=false does not turn off in the official images (their frontend
# is built with it on): the project's superset_config.py keeps Superset's own content security policy of the line, less
# the pixel's origins, so the browser refuses it before sending it.
#
# The runtimes:
#   - DDEV (the default): a generic project; Superset and PostgreSQL are services of the project
#     (.ddev/docker-compose.superset.yaml), and the router sends the project's address to Superset.
#   - Docker Compose, Podman and Kubernetes (--runtime docker, podman, kubernetes): the core's runtime layer
#     (webship/workspace#841): Superset's image as the stack (rt_stack image), its server as the web container's own
#     (rt_serve), PostgreSQL as a service of the project (rt_service).
# Lando and Docksal are not proven for it yet: asked for one, the builder says so and changes nothing.
#
# The project's folder: superset-image/ (its image's Dockerfile, superset_config.py, create_admin.py, shop.py) and
# .webship-superset/ (Superset's settings and PostgreSQL's, which only you can read).
#
# A project of this builder is recognised by its mark (.ddev/config.superset.yaml on DDEV, `platform: superset` in
# compose.yaml elsewhere), and these names are the ones the core's tools look for:
#   set_superset_users          the default accounts                        (cmd-tools-add-users.sh <project> superset)
#   add_superset_users          make them (the admin, its password set)      (the same tool, and the builder at --install)
#   cancel_superset_users       keep them from signing in                    (cmd-tools-cancel-users.sh <project> superset)
#   testing_configure_superset  the step pack in the testing stack           (cmd-tools-testing.sh <project>)
#   superset_is_project, superset_export_db, superset_import_db, superset_db_extension
#                               the database hook                            (the row's Backup and Restore, core 1.0.42)

# The step pack a project is tested with, and the release line it is required at.
readonly SUPERSET_STEPS_PACKAGE='@webship-js/superset-steps';
readonly SUPERSET_STEPS_VERSION='^2.0.0';

# The lines of Superset the builder is proven with: the official images (their default, lean variant) by digest.
readonly SUPERSET_LINES='6.1.0 5.0.0';
readonly SUPERSET_DEFAULT_LINE='6.1.0';
readonly SUPERSET_IMAGE_6_1_0='docker.io/apache/superset@sha256:16b50bbef6648912a79e3293d418fefa743ce555d36c5af6b85d859119ed7f88';
readonly SUPERSET_IMAGE_5_0_0='docker.io/apache/superset@sha256:09735adaae3945c5a8fabbeca31a7954c8c74de195702ba61622aee8604d5c55';

# PostgreSQL 17, pinned by digest (docker.io/library/postgres:17-alpine).
readonly SUPERSET_POSTGRES_IMAGE='docker.io/library/postgres@sha256:f9cf3e1f0066f0eb0c48707d864f0ac5941e9ff454a072077d97a4d278d07d73';

# The port Superset listens on in its container, the folder of its image, and the builder's own folder.
readonly SUPERSET_PORT='8088';
readonly SUPERSET_APP='superset-image';
readonly SUPERSET_OWN='.webship-superset';

# The extension of the plugin's own dumps (pg_dump's custom format).
readonly SUPERSET_DB_EXTENSION='.dump';

# The runtimes a project is built on.
readonly SUPERSET_RUNTIMES='ddev docker podman kubernetes';

# The command that serves Superset: its schema, its admin and superset init (each safe to run again), then the gunicorn
# command of the image's own start script, run itself, so that it takes a stop.
readonly SUPERSET_GUNICORN='gunicorn --bind 0.0.0.0:8088 --access-logfile - --error-logfile - --workers 1 --worker-class gthread --threads 20 --log-level info --timeout 60 --keep-alive 2 --max-requests 0 --max-requests-jitter 0 --limit-request-line 0 --limit-request-field_size 0';

# The default account, the one a scenario signs in as: Superset's admin, made by the builder with the workspace's
# password. Accounts are configuration, made once on the site.
function set_superset_users() {
  users=(admin);
  user_admin_name='admin' ; user_admin_mail='admin@example.com' ; user_admin_password='dD.123123ddd' ;
  user_admin_fullname='Webship Admin' ; user_admin_role='Admin' ;
}

# The image of a line (6.1.0 by default).
function superset_image() {
  case "${1:-${SUPERSET_DEFAULT_LINE}}" in
    6.1.0) echo "${SUPERSET_IMAGE_6_1_0}" ;;
    5.0.0) echo "${SUPERSET_IMAGE_5_0_0}" ;;
    *) return 1 ;;
  esac
}

# The runtime of the project in this folder, or of a new build (--runtime, else the workspace's setting, else DDEV).
function superset_runtime() {
  if declare -f runtime_of > /dev/null ; then runtime_of ; else echo 'ddev' ; fi
}

# The address of the project in this folder: https://<name>.ddev.site on DDEV, http://127.0.0.1:<port> on Docker
# Compose and Podman, the node's address and a port on Kubernetes. Asked after `ddev config`.
function superset_url() {
  if declare -f rt_url > /dev/null ; then rt_url ; else echo "https://${PROJECT_NAME}.ddev.site" ; fi
}

# Is this folder a project of the Superset builder? On DDEV the builder leaves .ddev/config.superset.yaml in it; on
# another runtime it claims the project (`platform: superset` in the x-webship block).
function superset_is_project() {
  local project_path="$1";
  [ -f "${project_path}/.ddev/config.superset.yaml" ] && return 0 ;
  declare -f rt_is_platform > /dev/null && rt_is_platform "${project_path}" superset ;
}

# The service of the project Superset runs in (DDEV: its own service; another runtime: the web container).
function superset_app_service() {
  if [ "$(superset_runtime)" = 'ddev' ] ; then echo 'superset' ; else echo 'web' ; fi
}

# A command in Superset's container with its settings: on DDEV its service has them (env_file); on another runtime
# they are read from the project's settings file first, as the server's own command reads them.
function superset_in_app() {
  local command="$1" ;
  if [ "$(superset_runtime)" = 'ddev' ] ; then
    ddev exec -s superset -d / "${command}" ;
  else
    ddev exec -s web -d / "$(superset_env_line "/var/www/html/${SUPERSET_OWN}/env") && ${command}" ;
  fi
}

# A command in the project's PostgreSQL, its input passed on.
function superset_pg() {
  ddev exec -s postgres -d / "$@" ;
}

# Superset's settings and PostgreSQL's (.webship-superset/env, .webship-superset/postgres.env), which only you can read:
# a secret key, a database password and the shop's reader's password of the project's own, made once and kept on later
# builds, and the admin with the workspace's password.
function superset_write_env() {
  local project_path="$1" own secret dbpass reader ;
  own="${project_path}/${SUPERSET_OWN}" ;
  mkdir -p -m 700 "${own}" || return 1 ;
  secret="$(sed -n 's/^SUPERSET_SECRET_KEY=//p' "${own}/env" 2> /dev/null)" ;
  dbpass="$(sed -n 's/^POSTGRES_PASSWORD=//p' "${own}/postgres.env" 2> /dev/null)" ;
  reader="$(sed -n 's/^SHOP_READER_PASSWORD=//p' "${own}/env" 2> /dev/null)" ;
  [ -n "${secret}" ] || secret="$(python3 -c 'import secrets; print(secrets.token_urlsafe(42))')" ;
  [ -n "${dbpass}" ] || dbpass="$(python3 -c 'import secrets; print(secrets.token_urlsafe(18))')" ;
  [ -n "${reader}" ] || reader="$(python3 -c 'import secrets; print(secrets.token_urlsafe(18))')" ;
  set_superset_users ;
  ( umask 077
    cat > "${own}/postgres.env" <<ENVEOF
# PostgreSQL of this Superset project, made by the Superset builder of the workspace. Read by its container; never printed.
POSTGRES_PASSWORD=${dbpass}
POSTGRES_DB=superset
ENVEOF
    cat > "${own}/env" <<ENVEOF
# The settings of this Superset project, made by the Superset builder of the workspace. Read by Superset's container;
# never printed.
SUPERSET_SECRET_KEY=${secret}
SUPERSET_META_HOST=postgres
SUPERSET_META_USER=postgres
SUPERSET_META_DATABASE=superset
SUPERSET_META_PASSWORD=${dbpass}
SUPERSET_ADMIN_USERNAME=${user_admin_name}
SUPERSET_ADMIN_PASSWORD=${user_admin_password}
SHOP_READER_PASSWORD=${reader}
ENVEOF
  ) ;
}

# Superset's settings put in the environment as a compose env file is read: each KEY=value line as it is, never
# through the shell.
function superset_env_line() {
  local env_file="$1" ;
  echo "while IFS= read -r l ; do case \"\$l\" in ''|'#'*) ;; *=*) export \"\${l%%=*}=\${l#*=}\" ;; esac ; done < ${env_file}" ;
}

# The command Superset's container runs on another runtime: its settings, PostgreSQL waited for (it starts beside it),
# then the schema, the admin, superset init and gunicorn.
function superset_serve_line() {
  local env_file="$1" ;
  echo "$(superset_env_line "${env_file}") && until python -c 'import socket; socket.create_connection((\"postgres\", 5432), 2)' 2> /dev/null; do sleep 2; done && superset db upgrade && python /app/site/create_admin.py && superset init && exec ${SUPERSET_GUNICORN} \"\$FLASK_APP\"" ;
}

# What DDEV is told: Superset's service and PostgreSQL's (the plugin's docker-compose.superset.yaml), their images in
# .env, and the mark that makes it a project of this builder.
function superset_write_ddev_config() {
  local project_path="$1" line="$2" from="${WORKSPACE_SCRIPTS}/plugins/superset" ;
  if [ ! -f "${from}/docker-compose.superset.yaml" ] ; then
    echo "docker-compose.superset.yaml is not in ${from}: install the plugin (plugins.sh --install superset)." ;
    return 1 ;
  fi
  mkdir -p "${project_path}/.ddev" || return 1 ;
  cp "${from}/docker-compose.superset.yaml" "${project_path}/.ddev/docker-compose.superset.yaml" || return 1 ;
  printf 'SUPERSET_IMAGE=%s\nSUPERSET_POSTGRES_IMAGE=%s\n' "$(superset_image "${line}")" "${SUPERSET_POSTGRES_IMAGE}" > "${project_path}/.ddev/.env" || return 1 ;
  cat > "${project_path}/.ddev/config.superset.yaml" <<YAMLEOF
# Superset in this project: its service and PostgreSQL's (docker-compose.superset.yaml), their images in .env, its
# image's files in ../${SUPERSET_APP}/, its settings in ../${SUPERSET_OWN}/. Written by the Superset builder of the
# workspace; build again rather than editing by hand.
# line: ${line}
YAMLEOF
}

# On another runtime than DDEV (webship/workspace#841): the plugin's claim, Superset's image as the stack, PostgreSQL
# as a service of the project, and Superset's server as the web container's own.
function superset_runtime_config() {
  local image="$1" ;
  rt_claim superset || return 1 ;
  rt_stack image "${image}" || return 1 ;
  rt_service postgres "${SUPERSET_POSTGRES_IMAGE}" --port 5432 --env-file "${SUPERSET_OWN}/postgres.env" --volume /var/lib/postgresql/data || return 1 ;
  rt_serve "${SUPERSET_PORT}" "$(superset_serve_line "/var/www/html/${SUPERSET_OWN}/env")" ;
}

# Superset's image on another runtime, built by the runtime's engine from superset-image/Dockerfile (its base by digest).
function superset_build_image() {
  local project_path="$1" image="$2" line="$3" engine=docker ;
  [ "$(superset_runtime)" = 'podman' ] && engine=podman ;
  echo "Building Superset's image (${image}) from ${SUPERSET_APP}/Dockerfile with ${engine}." ;
  ( cd "${project_path}/${SUPERSET_APP}" && "${engine}" build --build-arg "SUPERSET_IMAGE=$(superset_image "${line}")" -t "${image}" . < /dev/null ) ;
}

# Wait until Superset answers its health check (from inside its container).
function superset_wait() {
  local attempt ;
  for attempt in $(seq 1 120) ; do
    if ddev exec -s "$(superset_app_service)" -d / "curl -fsS -o /dev/null http://127.0.0.1:${SUPERSET_PORT}/health" < /dev/null > /dev/null 2>&1 ; then return 0 ; fi
    sleep 3 ;
  done
  echo "Superset does not answer its health check (/health)." ;
  return 1 ;
}

# The files of Superset's image in superset/: the plugin's Dockerfile, superset_config.py, create_admin.py and shop.py.
function superset_get_app() {
  local project_path="$1" from="${WORKSPACE_SCRIPTS}/plugins/superset" ;
  if [ ! -f "${from}/Dockerfile" ] ; then
    echo "The files of Superset's image are not in ${from}: install the plugin (plugins.sh --install superset)." ;
    return 1 ;
  fi
  mkdir -p "${project_path}/${SUPERSET_APP}" && cp "${from}/Dockerfile" "${from}/superset_config.py" "${from}/create_admin.py" "${from}/shop.py" "${project_path}/${SUPERSET_APP}/" ;
}

# Build a project from nothing: the project and its containers, Superset's image, PostgreSQL, and with --install
# Superset served and checked; with --with-shop the step pack's shop in it.
function superset_build() {
  trim_project_name ;
  local base_url runtime line="${LINE:-${SUPERSET_DEFAULT_LINE}}" ;
  runtime="$(superset_runtime)" ;
  if ! superset_image "${line}" > /dev/null ; then
    echo "Superset ${line} is not a line this builder is proven with: ${SUPERSET_LINES}. Nothing was changed." ;
    exit 1 ;
  fi
  if [ "${RUNTIME:-_none_}" != '_none_' ] && [ "${RUNTIME}" != "${runtime}" ] ; then
    echo "--runtime ${RUNTIME} needs a Webship Workspace with the container runtimes (webship/workspace#694): update the workspace, or build on DDEV." ;
    exit 1 ;
  fi
  case " ${SUPERSET_RUNTIMES} " in
    *" ${runtime} "*) ;;
    *) echo "Superset builds on DDEV, Docker Compose, Podman and Kubernetes for now (--runtime ddev, docker, podman or kubernetes), not on ${runtime}: that runtime is not proven for it yet. Nothing was changed." ; exit 1 ;;
  esac
  if ! declare -F export_project_db > /dev/null ; then
    echo "Superset keeps its metadata in a PostgreSQL of its own, which the row's Backup and Restore reach through the core's database hook: it needs Webship Workspace 1.0.42 or newer (webship/workspace#937). Update the workspace. Nothing was changed." ;
    exit 1 ;
  fi
  if [ "${runtime}" != 'ddev' ] && ! declare -f rt_service > /dev/null ; then
    echo "Superset on ${runtime} needs a Webship Workspace whose runtimes take an application's own image and services (webship/workspace#841, #900): update the workspace, or build on DDEV." ;
    exit 1 ;
  fi
  if [ ${#PROJECT_NAME} -gt 40 ] || ! [[ "${PROJECT_NAME}" =~ ^[a-z0-9][a-z0-9-]*$ ]] ; then
    echo "The project name ${PROJECT_NAME} must be small letters, digits and dashes (its address and its containers take it). Nothing was changed." ;
    exit 1 ;
  fi
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;

  cd ${WORKSPACE_ROOT}/${doc_name} || exit 1 ;

  # A project of the same name goes first, with its containers and its PostgreSQL volume.
  drop_database ;
  rm -rf "${PROJECT_NAME:?}" ;
  mkdir -p "${PROJECT_NAME}" ;
  cd "${project_path}" || exit 1 ;

  superset_get_app "${project_path}" || exit 1 ;

  # A generic project without DDEV's database: Superset and its PostgreSQL are its own.
  ddev config --project-type=generic --webserver-type=generic --docroot="" --project-name=${PROJECT_NAME} \
    --omit-containers=db --auto < /dev/null || exit 1 ;
  base_url="$(superset_url)" ;
  superset_write_env "${project_path}" || exit 1 ;
  echo "${line}" > "${project_path}/${SUPERSET_OWN}/line" ;
  local image="superset-${PROJECT_NAME}:${line}" ;
  if [ "${runtime}" == 'ddev' ] ; then
    superset_write_ddev_config "${project_path}" "${line}" || exit 1 ;
  else
    superset_build_image "${project_path}" "${image}" "${line}" || { echo "Superset's image could not be built." ; exit 1 ; } ;
    superset_runtime_config "${image}" || { echo "Superset's stack could not be written through the runtime layer." ; exit 1 ; } ;
  fi

  if [ "${INSTALL}" == 'yes' ] || [ "${WITH_SHOP}" == 'yes' ] ; then
    echo "Starting the project: Superset ${line}${runtime:+ on ${runtime}}, and PostgreSQL 17." ;
    ddev_up start -y < /dev/null || exit 1 ;
    superset_wait || exit 1 ;
    if [ "${WITH_SHOP}" == 'yes' ] ; then
      superset_load_shop || exit 1 ;
    fi
    echo "${doc_name} ${PROJECT_NAME} is served: Superset ${line}, its metadata in PostgreSQL 17${WITH_SHOP:+$( [ "${WITH_SHOP}" = yes ] && echo ', with the shop')}." ;
    echo "Sign in as admin (the workspace's password) at ${base_url}" ;
  else
    echo "${doc_name} ${PROJECT_NAME} is ready: Superset ${line}." ;
    if [ "${runtime}" = 'ddev' ] ; then
      echo "Serve it with: cd ${PROJECT_NAME} && ddev start   (or build with --install)" ;
    else
      echo "Serve it with Start in its row of the dashboard (or build with --install)" ;
    fi
  fi

  if [ "${LAUNCH}" == 'yes' ] ; then
    ddev launch ;
  fi

  cd ${WORKSPACE_ROOT}/${doc_name};
}

# Into the project of this builder named PROJECT_NAME, from its folder.
function superset_enter_project() {
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;
  if ! superset_is_project "${project_path}" ; then
    echo "${doc_name}/${PROJECT_NAME} is not a project of the Superset builder." ;
    return 1 ;
  fi
  cd "${project_path}" || return 1 ;
}

# The step pack's shop in the project (shop.py, in Superset's container): a database shop beside the metadata, read by
# its own account, and its connection, dataset, charts and dashboard through Superset's REST API.
function superset_load_shop() {
  echo "Loading the shop: its database beside Superset's metadata, and its connection, dataset, charts and dashboard." ;
  superset_in_app "python /app/site/shop.py" < /dev/null ;
}

# Make the default account: Superset's admin, or its password set again when it is there (create_admin.py, in
# Superset's container, with the workspace's password from the project's settings).
function add_superset_users() {
  superset_enter_project || return 1 ;
  set_superset_users ;
  local status=0 ;
  echo " ---------------------------------------------------------------- ";
  echo "      User name: ${user_admin_name}";
  echo "      User role: ${user_admin_role}";
  echo " ================================================================= ";
  superset_in_app "python /app/site/create_admin.py" < /dev/null 2>&1 | tail -1 || status=1 ;
  cd ${WORKSPACE_ROOT}/${doc_name};
  return ${status} ;
}

# The admin is the project's only account and stays: nothing to keep from signing in.
function cancel_superset_users() {
  echo "  The admin is the only account of a Superset project of this builder, and stays: nothing was changed." ;
}

# ---------------------------------------------------------------------------------------------------------------------
# The database hook (webship/workspace#937): the row's Backup and Restore ask these first, on every runtime.
# ---------------------------------------------------------------------------------------------------------------------

# The extension of the plugin's own dumps.
function superset_db_extension() {
  echo "${SUPERSET_DB_EXTENSION}" ;
}

# Write Superset's metadata to <file>, in the project's folder: pg_dump's custom format, or a gzipped SQL dump for a
# file named *.sql.gz (what the safety dump before a remove and a clone ask for).
function superset_export_db() {
  local file="$1" ;
  case "${file}" in
    *.sql.gz)
      superset_pg pg_dump -U postgres --no-owner --no-privileges superset < /dev/null | gzip > "${file}" ;
      [ "${PIPESTATUS[0]}" -eq 0 ] && gunzip -c "${file}" 2> /dev/null | tail -c 200 | grep -q 'PostgreSQL database dump complete' ;;
    *)
      superset_pg pg_dump -U postgres -Fc --no-owner --no-privileges superset < /dev/null > "${file}" \
        && [ "$(head -c 5 "${file}")" = 'PGDMP' ] ;;
  esac || {
    echo "The database of $(basename "$(pwd)") could not be dumped to ${file##*/}." >&2 ;
    rm -f "${file}" ;
    return 1 ;
  }
  echo "The database of $(basename "$(pwd)") (PostgreSQL 17, Superset's metadata) is in ${file}." ;
}

# Superset's workers start again with new connections to its metadata: gunicorn's master (the oldest gunicorn of the
# container) is told HUP, which starts new workers and lets the old ones go; then Superset answers again.
function superset_reload_app() {
  ddev exec -s "$(superset_app_service)" -d / 'm="" ; for p in /proc/[0-9]* ; do case "$(tr "\0" " " 2> /dev/null < "$p/cmdline")" in *bin/gunicorn\ *) n="${p##*/}" ; if [ -z "$m" ] || [ "$n" -lt "$m" ] ; then m="$n" ; fi ;; esac ; done ; [ -n "$m" ] && kill -HUP "$m"' < /dev/null > /dev/null 2>&1 \
    || echo "Superset's workers could not be started again: restart the project if it does not answer." >&2 ;
  sleep 2 ;
  superset_wait > /dev/null ;
}

# Put <file> back as Superset's metadata: checked first (a custom-format dump pg_restore can list, or a gzipped SQL
# dump that ends where pg_dump ends it), into a database of its own, and only a whole restore takes the place of
# superset. The connections go while the restored database takes its name, and Superset's workers start again.
function superset_import_db() {
  local file="$1" kind project ;
  project="$(basename "$(pwd)")" ;
  if [ "$(head -c 5 "${file}" 2> /dev/null)" = 'PGDMP' ] ; then
    kind=custom ;
    superset_pg pg_restore --list < "${file}" > /dev/null 2>&1 || { echo "${file##*/} is not a whole dump: pg_restore cannot read its list. Nothing was changed." >&2 ; return 1 ; } ;
  elif gzip -t "${file}" 2> /dev/null && gunzip -c "${file}" | head -c 4096 | grep -q 'PostgreSQL database dump' \
       && gunzip -c "${file}" | tail -c 200 | grep -q 'PostgreSQL database dump complete' ; then
    kind=sql ;
  else
    echo "${file##*/} is not a dump of a PostgreSQL database (pg_dump's custom format, or its gzipped SQL). Nothing was changed." >&2 ;
    return 1 ;
  fi
  echo "This replaces the database of ${project} (PostgreSQL 17, Superset's metadata) with ${file##*/}." ;
  superset_pg psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -c 'SET client_min_messages = warning' \
    -c 'DROP DATABASE IF EXISTS superset_restore WITH (FORCE)' -c 'CREATE DATABASE superset_restore' < /dev/null || return 1 ;
  if [ "${kind}" = custom ] ; then
    superset_pg pg_restore -U postgres -d superset_restore --no-owner --no-privileges --exit-on-error < "${file}" ;
  else
    gunzip -c "${file}" | superset_pg psql -U postgres -d superset_restore -v ON_ERROR_STOP=1 -q > /dev/null ;
  fi || {
    superset_pg psql -U postgres -d postgres -q -c 'SET client_min_messages = warning' -c 'DROP DATABASE IF EXISTS superset_restore WITH (FORCE)' < /dev/null > /dev/null ;
    echo "${file##*/} did not go in whole. The database of ${project} is as it was." >&2 ;
    return 1 ;
  }
  if ! superset_pg psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -c 'SET client_min_messages = warning' \
      -c 'DROP DATABASE IF EXISTS superset_before_restore WITH (FORCE)' -c 'ALTER DATABASE superset WITH ALLOW_CONNECTIONS false' \
      -c "SELECT pg_terminate_backend(pid, 5000) FROM pg_stat_activity WHERE datname = 'superset' AND pid <> pg_backend_pid()" \
      -c 'BEGIN' -c 'ALTER DATABASE superset RENAME TO superset_before_restore' -c 'ALTER DATABASE superset_restore RENAME TO superset' -c 'COMMIT' \
      < /dev/null > /dev/null ; then
    superset_pg psql -U postgres -d postgres -q -c 'SET client_min_messages = warning' -c 'ALTER DATABASE superset WITH ALLOW_CONNECTIONS true' \
      -c 'DROP DATABASE IF EXISTS superset_restore WITH (FORCE)' < /dev/null > /dev/null 2>&1 ;
    echo "The restored database could not take the place of superset: the database of ${project} is as it was." >&2 ;
    return 1 ;
  fi
  superset_pg psql -U postgres -d postgres -q -c 'DROP DATABASE superset_before_restore WITH (FORCE)' < /dev/null > /dev/null ;
  superset_reload_app ;
  echo "The database of ${project} is now ${file##*/}." ;
}

# ---------------------------------------------------------------------------------------------------------------------
# The step pack in the testing stack
# ---------------------------------------------------------------------------------------------------------------------

# The step pack in the testing stack of a project of this builder. The core's testing_configure calls this in the
# project folder once webship-js is scaffolded and before the dependencies are installed; for a project that is not
# one of this builder it changes nothing.
#
# It adds the pack to package.json; lists its step definitions in cucumber.js after webship-js's own; gives the suite
# the project's address where the scaffold has its placeholder; adds the account the scenarios name
# (worldParameters.users: admin, its password from the environment, the workspace's by default); lets through the
# console errors a stock Superset of the project's line logs itself, by their exact text (the step pack's own list);
# and writes a first feature when the project has none of its own. Every part is skipped when it is already done, so
# a second run adds what the first missed and never resets a suite.
function testing_configure_superset() {
  local project_path="$1";
  superset_is_project "${project_path}" || return 0 ;
  if [ ! -f "${project_path}/cucumber.js" ] || [ ! -f "${project_path}/package.json" ] ; then
    echo "  Superset: cucumber.js is not here yet — run the testing setup again once webship-js is scaffolded." ;
    return 1 ;
  fi
  local line address ;
  line="$(cat "${project_path}/${SUPERSET_OWN}/line" 2> /dev/null)" ;
  line="${line:-${SUPERSET_DEFAULT_LINE}}" ;
  address="$(cd "${project_path}" && PROJECT_NAME="${PROJECT_NAME:-$(basename "${project_path}")}" superset_url)" ;

  echo "Adding the Superset step pack (${SUPERSET_STEPS_PACKAGE} ${SUPERSET_STEPS_VERSION}).";

  python3 - "${project_path}" "${SUPERSET_STEPS_PACKAGE}" "${SUPERSET_STEPS_VERSION}" "${line}" "${address}" <<'PYEOF' || return 1
import json, re, sys

project, pack, version, line, address = sys.argv[1:6]

pkg_file = project + '/package.json'
pkg = json.load(open(pkg_file))
if pack not in pkg.get('dependencies', {}) and pack not in pkg.get('devDependencies', {}):
    pkg.setdefault('devDependencies', {})[pack] = version
    open(pkg_file, 'w').write(json.dumps(pkg, indent=2) + '\n')
    print('  package.json: %s %s' % (pack, version))

cucumber_file = project + '/cucumber.js'
src = open(cucumber_file).read()
before = src

# The pack's step definitions after webship-js's own.
if ('node_modules/%s/' % pack) not in src:
    entry = "'node_modules/%s/tests/step-definitions/*.js'," % pack
    core = re.search(r"^([ \t]*)'node_modules/webship-js/tests/step-definitions/[^']*',.*$", src, re.M)
    opening = re.search(r"^([ \t]*)require:[ \t]*\[[ \t]*$", src, re.M)
    if core:
        src = src[:core.end()] + '\n' + core.group(1) + entry + src[core.end():]
    elif opening:
        src = src[:opening.end()] + '\n' + opening.group(1) + '  ' + entry + src[opening.end():]
    else:
        sys.exit("  cucumber.js has no require list this can add to. Add this line to it:\n    " + entry)
    print('  cucumber.js: the step definitions of %s' % pack)

wp = re.search(r"^([ \t]*)worldParameters:[ \t]*\{[ \t]*$", src, re.M)

# The account the scenarios name (its password from the environment).
if wp and not re.search(r"^\s*users:\s*\{", src, re.M):
    indent = wp.group(1) + '  '
    users = ["users: {", "  admin: { username: process.env.SUPERSET_ADMIN_USERNAME || 'admin', password: process.env.SUPERSET_ADMIN_PASSWORD || 'dD.123123ddd' },", "},"]
    src = src[:wp.end()] + '\n' + '\n'.join(indent + l for l in users) + src[wp.end():]
    print('  cucumber.js: the account admin (SUPERSET_ADMIN_PASSWORD)')
    wp = re.search(r"^([ \t]*)worldParameters:[ \t]*\{[ \t]*$", src, re.M)

# The console errors a stock Superset of this line logs itself, by their exact text (the step pack's own list).
v = line.replace('.', '\\.')
both = [
    "^Loading the image 'https://apachesuperset\\.gateway\\.scarf\\.sh/pixel/[0-9a-f-]+/%s//null' violates the following Content Security Policy directive: \"img-src [^\"]*\"\\. The action has been blocked\\.$" % v,
    "^Failed to load resource: the server responded with a status of (?:400|422) \\([^)]*\\) @ [^ ]+/api/v1/database/validate_parameters/$",
]
own = {
    '6.1.0': [
        "^A bad HTTP response code \\(404\\) was received when fetching the script\\.$",
        "^Service Worker registration failed: TypeError: Failed to register a ServiceWorker for scope \\('[^']+/static/'\\) with script \\('[^']+/static/service-worker\\.js'\\): A bad HTTP response code \\(404\\) was received when fetching the script\\.$",
        "^AG Grid: error #200 Visit https://www\\.ag-grid\\.com/react-data-grid/errors/200\\?_version_=35\\.0\\.1&gridId=\\d+&gridScoped=false&rowModelType=clientSide&isUmd=false&moduleName=(?:SharedRowSelection&reasonOrId=rowSelection|EventApi&reasonOrId=api\\.addEventListener)\\s*\\n\\s*Alternatively register the ValidationModule to see the full message in the console\\.\\s*$",
        "^AG Grid: error #16 Visit https://www\\.ag-grid\\.com/react-data-grid/errors/16\\?_version_=35\\.0\\.1&expression=node\\.rowIndex%2B1&params=%7B%7D&e=EvalError%3A\\+Evaluating\\+a\\+string\\+as\\+JavaScript\\+violates\\+the\\+following\\+Content\\+Security\\+Policy\\+directive\\+because\\+%27unsafe-eval%27\\+is\\+not\\+an\\+allowed\\+source\\+of\\+script%3A\\+script-src\\+%27self%27\\+%27strict-dynamic%27\\+%27nonce-[A-Za-z0-9_-]+%27%22\\.%0A\\s*\\n\\s*Alternatively register the ValidationModule to see the full message in the console\\.\\s*$",
    ],
    '5.0.0': [
        "^Loading the font 'data:font/woff2;charset=utf-8;base64,[A-Za-z0-9+/=.]+' violates the following Content Security Policy directive: \"default-src 'self'\"\\. Note that 'font-src' was not explicitly set, so 'default-src' is used as a fallback\\. The action has been blocked\\.$",
    ],
}
if wp and 'apachesuperset' not in src:
    patterns = both + own.get(line, [])
    js = json.dumps('|'.join(patterns))
    empty = re.search(r"(\bignore:\s*)(''|\"\"|null)", src)
    block = re.search(r"^([ \t]*)javascript:[ \t]*\{[ \t]*$", src, re.M)
    if empty:
        src = src[:empty.start(2)] + js + src[empty.end(2):]
    elif block:
        src = src[:block.end()] + '\n' + block.group(1) + '  ignore: ' + js + ',' + src[block.end():]
    else:
        indent = wp.group(1) + '  '
        src = (src[:wp.end()] + '\n' + indent + "// The console errors a stock Superset %s logs itself (the step pack's README, The console)." % line +
               '\n' + indent + 'javascript: { ignore: ' + js + ' },' + src[wp.end():])
    print('  cucumber.js: the console errors a stock Superset %s logs itself, let through by their exact text' % line)

placeholder = "process.env.LAUNCH_URL || 'http://localhost:8080'"
if address and placeholder in src:
    src = src.replace(placeholder, "process.env.LAUNCH_URL || '%s'" % address)
    print('  cucumber.js: the address of the project (%s)' % address)

if src != before:
    open(cucumber_file, 'w').write(src)
PYEOF

  # A first feature, when the project has none yet: signing in and out, and the version of its line.
  local feature="${WORKSPACE_SCRIPTS}/plugins/superset/site.feature" ;
  if [ -f "${feature}" ] && [ ! -f "${project_path}/tests/features/site.feature" ] ; then
    mkdir -p "${project_path}/tests/features" && sed "s/__LINE__/${line}/g" "${feature}" > "${project_path}/tests/features/site.feature" \
      && echo "  tests/features/site.feature: a first feature" ;
  fi
}
