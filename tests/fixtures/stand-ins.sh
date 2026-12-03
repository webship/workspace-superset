# Stand-ins for the commands the Superset plugin's functions run, for its tests: ddev (and what it runs in Superset's and
# PostgreSQL's containers), docker, podman and the core's helpers, each call written to $LOG. Nothing here reaches a
# container or the network.
#   FAIL   dump | short | list | restore | swap: that step fails (short: a dump cut before its end)

trim_project_name() { :; }
drop_database() { echo "drop_database" >> "${LOG}" ; }
ddev_up() { ddev "$@" ; }
# The core's database hook (webship/workspace#937, core 1.0.42): its presence is what the builder asks for.
export_project_db() { echo "export_project_db $*" >> "${LOG}" ; }

ddev() {
  echo "ddev $*" >> "${LOG}" ;
  case "$*" in
    *"pg_dump -U postgres -Fc"*) [ "${FAIL:-}" = dump ] && return 1 ; printf 'PGDMP\001\016fake' ;;
    *"pg_dump -U postgres --no-owner"*)
      printf -- '--\n-- PostgreSQL database dump\n--\n\nCREATE TABLE public.dashboards (id integer);\n' ;
      [ "${FAIL:-}" = short ] || printf -- '\n--\n-- PostgreSQL database dump complete\n--\n\n' ;;
    *"pg_restore --list"*) cat > /dev/null ; [ "${FAIL:-}" = list ] && return 1 ;;
    *"pg_restore -U postgres -d superset_restore"*|*"psql -U postgres -d superset_restore"*) cat > /dev/null ; [ "${FAIL:-}" = restore ] && return 1 ;;
    *"ALTER DATABASE superset RENAME TO superset_before_restore"*) [ "${FAIL:-}" = swap ] && return 1 ;;
  esac
  return 0 ;
}

docker() { echo "docker $*" >> "${LOG}" ; return 0 ; }
podman() { echo "podman $*" >> "${LOG}" ; return 0 ; }
