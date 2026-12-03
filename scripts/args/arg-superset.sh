#!/usr/bin/env bash

argparse "$@" <<ARGEOF || exit 1
parser.add_argument('PROJECT_NAME',
                    help='The name of the project: its folder, and its project on the container runtime.')
parser.add_argument('--runtime',
                    dest='RUNTIME',
                    default="_none_",
                    choices=['ddev', 'docker', 'podman', 'kubernetes'],
                    help='The container runtime to build on: ddev (the default, or container.runtime of settings.yml), docker (Docker Compose), podman or kubernetes.')
parser.add_argument('--line',
                    dest='LINE',
                    default="6.1.0",
                    choices=['6.1.0', '5.0.0'],
                    help='The line of Superset: 6.1.0, the latest, or 5.0.0, the last of 5 (each the official image by its digest). [default %(default)s]')
parser.add_argument('-i', '--install',
                    action='store_true',
                    default=False,
                    help="Start Superset (its schema, its admin with the workspace password, superset init) and check that it answers at its address: https://<name>.ddev.site on DDEV, a port of this machine on Docker Compose and Podman, a port of the node on Kubernetes.")
parser.add_argument('--with-shop',
                    dest='WITH_SHOP',
                    action='store_true',
                    default=False,
                    help="Start Superset and load the step pack's shop into it: a database beside its metadata, and its connection, a dataset, three charts and the dashboard Webship shop.")
parser.add_argument('-l', '--launch',
                    action='store_true',
                    default=False,
                    help='Open Superset in a browser when it is ready.')
ARGEOF
