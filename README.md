<p align="center"><img src="https://raw.githubusercontent.com/webship/workspace-superset/1.0.x/assets/logo.svg" alt="Apache Superset icon" width="96"></p>

# @webship.co/workspace-superset

<!-- links:start -->
**Links:** [npm](https://www.npmjs.com/package/@webship.co/workspace-superset) · [GitHub](https://github.com/webship/workspace-superset) · [Issues](https://github.com/webship/workspace-superset/issues) · [Releases](https://github.com/webship/workspace-superset/releases) · [Docs](https://webship.co/docs/webship-workspace/1.0.x/plugins/superset) · [Webship Workspace](https://webship.co/docs/webship-workspace/1.0.x)
<!-- links:end -->

Apache Superset for the [Webship Workspace](https://github.com/webship/workspace) dashboard: a builder that runs
Superset from its official image by digest (6.1.0, or 5.0.0) in a container of its own, its metadata in a PostgreSQL 17
of its own; the [Superset step pack](https://github.com/webship/superset-steps) wired into the testing setup of that
project; and its AI items — two agents, a skill, a command and two prompts for building and testing Superset projects —
each listed in the workspace folder of its kind.

Superset brings its own language in its own container: Python runs in its own image, the official image (its default,
lean variant) with the PostgreSQL driver added (`psycopg2-binary`, with the image's own `uv`), since the lean image
carries no database driver. Nothing of Python, pip or uv runs on the machine.

- **Its server is gunicorn itself.** The image's own start script, `run-server.sh`, runs gunicorn from bash without
  `exec`, so a stop never reaches gunicorn: as the container's first process bash ignores it and is killed after the
  timeout (10 s, exit 137), and under an init gunicorn is killed with bash. The plugin runs the script's own gunicorn
  command itself, under an init: a stop takes 1.5 s and gunicorn shuts down cleanly ("Handling signal: term" …
  "Shutting down: Master").
- **Its metadata is in PostgreSQL**, the project's own (database `superset`): Superset's docs keep SQLite for
  development, and under gunicorn's threads SQLite answers "database is locked". The row's Backup and Restore reach it
  through the plugin's database hook (`pg_dump`, `pg_restore`).
- **The telemetry pixel is blocked;** `SCARF_ANALYTICS=false` doesn't reach the official image's frontend (it is built
  with it on). The project's `superset_config.py` keeps Superset's own content security policy of its line, less the
  pixel's two origins, so the browser refuses the pixel before it is sent.
- **Its admin** is `admin` with the workspace's password; no examples are loaded. With `--with-shop`, the step pack's
  shop is loaded: a database `shop` beside the metadata, read by an account of its own, and through Superset's REST API
  its connection "Webship shop", a dataset, three charts and the dashboard "Webship shop" with a filter on the region.

The workspace is container-based (DDEV by default): a project is a row like any other, so the row menus the core draws
(start, stop, launch, backup, restore, clone, remove, tests) work on it. The builder builds on DDEV by default, and with
`--runtime` on Docker Compose, Podman or a Kubernetes cluster: see [Runtimes](#runtimes). It needs Webship Workspace
1.0.42 or newer, the core with the database hook (webship/workspace#937), and says so on an older one before it makes
anything.

## Install

```bash
cd ~/workspace
bash core/scripts/plugins.sh --require superset --with-needs     # npm install into the dashboard
bash core/scripts/plugins.sh --activate superset --with-needs    # plugins.superset in settings.yml
bash core/scripts/plugins.sh --install superset                  # the builder, functions, args, AI items
bash core/scripts/plugins.sh --configure superset                # nothing to configure: it has no settings file
```

Or the same steps with the core's command line, from the workspace: `webship-workspace plugin require superset --with-needs`, then `plugin activate`, `plugin install` (and `plugin configure`) with the same name.

The same four steps are buttons on the dashboard's **Settings → Plugins** page. `--install` is idempotent.
`--uninstall` removes what it placed; an AI item you edited stays.

| What | Lands in |
| --- | --- |
| `cmd-superset-project.sh` | every active sites folder: `dev/`, `test/`, `sandboxes/`, `demos/` |
| The agents `superset-builder`, `superset-tester` | `ai-agents/` |
| The skill `superset-scenarios` | `ai-skills/` |
| The command `/superset-test` | `ai-commands/` |
| The prompts `superset-build-and-test`, `superset-scenarios-for-a-project` | `ai-prompts/` |

## What it needs

A workspace starts empty, so the manifest says what else this plugin needs (`needs`):

- one sites folder, for the builder: `dev`, `test`, `sandboxes`, `demos` (`dev` is the one added when none is there).
  The folder also carries `cmd-tools-testing.sh`, the Users tools and the backup script this plugin's hooks answer to.
- `ai-agents`, `ai-skills`, `ai-commands` and `ai-prompts`: the AI folders its items are placed in.

Everything the builder runs for a project runs in the project's own containers, through the container tool the
workspace already needs; the plugin asks for no command of its own on the machine. Superset's image is built from the
official image, which is downloaded once (0.87 GB for 6.1.0, 2.66 GB for 5.0.0).

## What the package holds

| Path | What it is |
| --- | --- |
| `commands/cmd-superset-project.sh` | The builder, in the Build list as **Apache Superset**, installed into every sites folder |
| `scripts/functions/fun-superset.sh` | The bash functions behind it; the names the core's tools look for (`set_superset_users`, `add_superset_users`, `cancel_superset_users`, `testing_configure_superset`) and the database hook (`superset_is_project`, `superset_export_db`, `superset_import_db`, `superset_db_extension`) |
| `scripts/args/arg-superset.sh` | Its argparse; the Build form draws the builder's flags from it |
| `scripts/docker-compose.superset.yaml` | On DDEV, Superset's service and PostgreSQL's, copied into the project's `.ddev/` |
| `scripts/superset/` | The files of Superset's image, copied into the project's `superset-image/`: `Dockerfile`, `superset_config.py`, `create_admin.py`, `shop.py` |
| `testing/site.feature` | The first feature a project gets when testing is set up |
| `ai/` | The agents, the skill, the command and the prompts |
| `src/index.ts` | `register(api)`: what the assistant is told about Superset here |
| `features/superset.feature`, `features/superset-runtimes.feature` | Scenarios for the dashboard's own browser suite |

## Users and roles

The accounts the plugin makes on a site, the ones a scenario signs in as, each with a real role of Superset (the build makes them with its own tools).

| User | Role in Superset | What they can do |
| --- | --- | --- |
| `admin` | Admin | Everything, incl. security |

More roles: planned (`analyst`, `viewer`).

Roles as Superset documents them: https://superset.apache.org/docs/security/

## The commands

### Build and serve

```bash
cd ~/workspace/dev
bash cmd-superset-project.sh bi1 --install                 # Superset 6.1.0 at https://bi1.ddev.site
bash cmd-superset-project.sh bi1 --with-shop               # and the step pack's shop in it
bash cmd-superset-project.sh bi1 --install --line 5.0.0    # Superset 5.0.0
bash cmd-superset-project.sh bi1 --install --runtime docker --launch
```

| Flag | What it does |
| --- | --- |
| `--line 6.1.0` / `--line 5.0.0` | The line of Superset: the official image by its digest |
| `--install` | Starts it: PostgreSQL, then Superset's schema, its admin, `superset init` and gunicorn; checks `/health` |
| `--with-shop` | Starts it and loads the step pack's shop |
| `--runtime ddev` / `docker` / `podman` / `kubernetes` | The container runtime |
| `--launch` | Opens it in a browser |

The builder deletes a project of the same name first. The project's folder holds `superset-image/` (the files of its image; not `superset/`, which Python would take for Superset's own package)
and `.webship-superset/` (its settings and PostgreSQL's, which only you can read: a secret key and passwords of the
project's own, kept by a later build).

### Its database

The row's Backup writes Superset's metadata with `pg_dump` (its custom format; a gzipped SQL dump for a `.sql.gz`),
checked to its end. The row's Restore checks the dump, restores it into a database of its own, and only a whole
restore takes the place of `superset`, in one step; Superset's workers then start again (gunicorn's HUP). The shop,
when loaded, is a database of its own beside it and is not in the dump.

### Test a project

```bash
bash cmd-tools-testing.sh bi1          # webship-js, the Superset step pack, the admin, the console's ignores, a first feature
bash cmd-tools-testing.sh bi1 --run
```

The testing setup adds `@webship-js/superset-steps` ^2.0.0, its step definitions, the account `admin`
(`SUPERSET_ADMIN_PASSWORD`, the workspace's by default), the project's address, and the console errors a stock
Superset of the project's line logs itself, by their exact text (the step pack's own list: the blocked pixel, the
database form's own check, and on 6.1 its service worker and AG Grid's errors, on 5.0 SQL Lab's font). Its first
feature signs in, reads the version of the line and signs out.

### Runtimes

| Runtime | The address | Proven with this builder |
| --- | --- | --- |
| DDEV (the default) | `https://<name>.ddev.site` | Superset 6.1.0 with the shop in 3 min 21 s the first time (its image built), its metadata in PostgreSQL 17, DDEV's db omitted; `/health` and the sign-in form 200; the testing setup (the step pack from its tarball before its release) and its first feature, 2 scenarios and 7 steps; the step pack's own features that read the shop (signing in, the lists, a chart in Explore, the dashboard and its filter, SQL Lab, the REST API): 11 scenarios, 67 steps, passed; the row's Backup wrote a `-db.dump` (pg_dump's custom format), the dashboard was renamed in the metadata, and the dump's import put its name back; started again with its data; a stop of its Superset in 1.2 s, exit 0, "Handling signal: term" … "Shutting down: Master" |
| Docker Compose (`--runtime docker`) | `http://127.0.0.1:<port>` | Superset 6.1.0 with the shop in 36 s with the image's layers cached, at its own port; the step pack's own features that read the shop (signing in, the lists, a chart in Explore, the dashboard and its filter, SQL Lab, the REST API): 11 scenarios, 67 steps, passed; the row's Backup wrote a `-db.dump` (pg_dump's custom format), the dashboard was renamed in the metadata, and the dump's import put its name back; a stop of its web container in 0.95 s, exit 0, gunicorn shutting down cleanly |
| Podman (`--runtime podman`) | `http://127.0.0.1:<port>` | Superset 6.1.0 with the shop in 79 s, its image built by Podman, at its own port; the step pack's own features that read the shop (signing in, the lists, a chart in Explore, the dashboard and its filter, SQL Lab, the REST API): 11 scenarios, 67 steps, passed; the row's Backup wrote a `-db.dump` (pg_dump's custom format), the dashboard was renamed in the metadata, and the dump's import put its name back; a stop in 1.75 s, exit 0, gunicorn shutting down cleanly |
| Kubernetes (`--runtime kubernetes`) | `http://<node address>:<NodePort>` | On kind: Superset 6.1.0 with the shop in 2 min 13 s, at the node's address; the step pack's own features that read the shop (signing in, the lists, a chart in Explore, the dashboard and its filter, SQL Lab, the REST API): 11 scenarios, 67 steps, passed; the row's Backup wrote a `-db.dump` (pg_dump's custom format), the dashboard was renamed in the metadata, and the dump's import put its name back; the pod's stop in 1.9 s, gunicorn shutting down cleanly |

Lando and Docksal are runtimes of the workspace too, not proven with this builder yet: it says so and stops, before
anything is made.

### Users

| Account | Made by |
| --- | --- |
| `admin` | The builder, at each start (`create_admin.py`, with the workspace's password); `cmd-tools-add-users.sh <name> superset` sets its password again |

It is the project's only account; `cmd-tools-cancel-users.sh <name> superset` leaves it.

## The AI items

| Item | Kind | What it is for |
| --- | --- | --- |
| `superset-builder` | agent | Builds and fixes Superset projects: its image, its PostgreSQL, its admin, its metadata's backup and restore |
| `superset-tester` | agent | Writes and runs scenarios with the step pack on the project (with the shop) |
| `superset-scenarios` | skill | The step pack's phrases, the rules that keep a suite green, three example features |
| `/superset-test <project>` | command | Sets the pack up when missing, matches every step, runs, reports |
| `superset-build-and-test` | prompt | Builds a project with the shop and proves it |
| `superset-scenarios-for-a-project` | prompt | Writes and runs scenarios for a project's dashboards, charts and SQL Lab |

Every item says the workspace is container-based (DDEV by default), and the agents and the skill send the reader to
the book *Automated Functional Testing Recipes* first.

## Develop it

```bash
npm install
npm test        # builds, then the unit tests: the manifest, the scripts, the AI items, the needs
npm run lint    # the TypeScript compiler, no output
```

CI runs the same on Node.js 24 and 26, checks that every shell script parses, and runs the plugin's webship-js
features against a dashboard with the plugin installed (`featuresSite`:
`cmd-superset-project.sh ci-superset --install --runtime docker`). `tests/fixtures/step-definitions.txt` holds the step
definitions of the step pack and of webship-js: every phrase an AI item shows must match one of them.

## Sponsor

Webship-js, its step packs, Webship Workspace and its plugins are free and open source. If they help your team, please [sponsor Webship](https://webship.co/sponsor). Sponsorship keeps them working with every new release of the platforms they test.

## License

ISC (see `LICENSE`).

## Logo

The logo is Simple Icons' Apache Superset icon (`icons/apachesuperset.svg` of simple-icons 16.37.0, Apache-2.0 as the
set lists it), in the colour the set lists for the brand (`#20A6C9`); its path is unmodified. Apache Superset,
Superset and their logo are trademarks of the Apache Software Foundation; this plugin is not affiliated with or
endorsed by it. The logo is not covered by this package's licence.

## Languages

The strings this plugin draws are in `i18n/en.json`, written from the sources by the core's extractor, and translated in `i18n/ar.json`, which the manifest's `translations` ships. On a dashboard drawn in Arabic the plugin's menus, pages and settings labels are in Arabic; an older dashboard shows the English text.

After changing a text a person reads, run `WORKSPACE_APP=<core>/core/workspace-app npm run i18n` and add its translation to each catalog: `npm test` fails on a string that is not in the catalogs.
