#!/usr/bin/env bash

# workspace-name: Apache Superset

# Installed by the Superset plugin (plugins.sh --install superset); __WORKSPACE__ is the workspace it was installed into.
#
# Run Apache Superset (6.1.0, the latest, or 5.0.0 with --line) from its official image by digest, with the PostgreSQL
# driver added, in a container of its own, its metadata in a PostgreSQL 17 of its own. Python, Superset's language, runs
# in its container, never on the machine. With --install Superset is started (its schema, its admin with the
# workspace's password, superset init) and checked; with --with-shop the step pack's shop is loaded into it (a
# database, its connection, a dataset, three charts and a dashboard). The workspace is container-based (DDEV by
# default, at https://<name>.ddev.site); --runtime docker, podman or kubernetes builds it on Docker Compose, Podman or a
# Kubernetes cluster instead, at the address that runtime gives.

# Bootstrap.
# Find the workspace tooling from this script, so a fresh clone needs no setup.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

# Distribution.
distribution_name="superset";
distribution_title="Apache Superset";
distribution_webroot="superset";

ARGPARSE_DESCRIPTION="Build an ${distribution_title} project in __WORKSPACE__"
# The args file comes with the plugin: core/scripts/plugins/superset/ is where plugins.sh --install puts it.
source ${WORKSPACE_SCRIPTS}/plugins/superset/args/arg-superset.sh || exit 1 ;

shift $#;

superset_build ;
