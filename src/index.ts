/**
 * Apache Superset for Webship Workspace: a plugin for Superset projects.
 *
 * What the package carries is placed by the installer from the manifest: the builder in the sites folders, its
 * functions, argparse and machine files (the project's compose services on DDEV, the files of Superset's image, a first
 * feature) under core/scripts/plugins/superset/, its AI items (ai/) in the AI folders. The builder runs Superset from its
 * official image by digest (6.1.0, or 5.0.0), with the PostgreSQL driver added, in a container of its own, its metadata in
 * a PostgreSQL 17 of its own, its server gunicorn itself so that a stop reaches it, and its telemetry pixel blocked by
 * its content security policy. Python, Superset's language, runs in its container, never on the machine. Its metadata is
 * the plugin's to back up and restore (the core's database hook: pg_dump and pg_restore). The step pack
 * (@webship-js/superset-steps) goes into the testing setup of such a project with the core's
 * `cmd-tools-testing.sh <project>`. The dashboard needs nothing drawn for it: the builder is in the Build list because
 * it is a cmd-*-project.sh, the row menus are the core's, the AI items are listed like any other. What register() adds
 * is what the assistant is told.
 *
 * Everything the dashboard is asked for goes through `api`; this package requires nothing from the dashboard's own
 * files, so it can be installed from npm and removed without a trace.
 */

import type { PluginApi } from '@webship.co/workspace-plugin-api';

/** The plugin's name, which its functions are named after. */
export const PLATFORM = 'superset';

/** The commands the installer places in every sites folder. */
export const COMMANDS = ['cmd-superset-project.sh'];

/** The agents the installer places in the AI Agents folder. */
export const AGENTS = ['superset-builder', 'superset-tester'];

/** The skill the installer places in the AI Skills folder (a folder each, with its SKILL.md). */
export const SKILLS = ['superset-scenarios'];

/** The slash command the installer places in the AI Commands folder. */
export const AI_COMMANDS = ['superset-test'];

/** The prompts the installer places in the AI Prompts folder: whole launch commands for a new session. */
export const PROMPTS = ['superset-build-and-test', 'superset-scenarios-for-a-project'];

/** What the assistant is told about Superset in this workspace. */
export function assistantContext(): string {
  return [
    'Apache Superset (a plugin, @webship.co/workspace-superset): its builder runs Superset from its official image by digest in a container of',
    'its own, with `bash cmd-superset-project.sh <name> --install` from a sites folder (dev, test, sandboxes, demos), at https://<name>.ddev.site:',
    '6.1.0 by default, or `--line 5.0.0`. The PostgreSQL driver is added to the image; its metadata is in a PostgreSQL 17 of its own (DDEV\'s db is',
    'omitted), whose data the plugin backs up with pg_dump and restores with pg_restore through the row\'s Backup and Restore (the core\'s database',
    'hook). Its admin is admin with the workspace\'s password; no examples are loaded; `--with-shop` loads the step pack\'s shop (a database, its',
    'connection "Webship shop", a dataset, three charts and the dashboard "Webship shop" with a filter on the region). Its server is gunicorn run',
    'itself, so that a stop reaches it, and its telemetry pixel is blocked by its content security policy (SCARF_ANALYTICS=false does not reach the',
    'official image\'s frontend). Python runs in its container, never on the machine. Its image\'s files are in <name>/superset-image/, its settings in',
    '<name>/.webship-superset/. `--runtime docker`, `podman` or `kubernetes` builds it on Docker Compose, Podman or a Kubernetes cluster instead.',
    '`bash cmd-tools-testing.sh <name>` sets up webship-js with the step pack @webship-js/superset-steps on such a project: its steps sign in, read',
    'its lists, connect a database, make a dataset and a chart, read a dashboard\'s charts and set its filters, run a query in SQL Lab and read its',
    'REST API, waiting on the platform\'s own answers.',
    `For building or fixing a Superset project, hand over to the agent \`${AGENTS[0]}\`; for testing one, to \`${AGENTS[1]}\`.`,
    `The plugin also places the skill ${SKILLS.map((a) => `\`${a}\``).join(', ')} (the step pack's phrases) in ai-skills/,`,
    `the command ${AI_COMMANDS.map((a) => `\`/${a} <project>\``).join(', ')} in ai-commands/ and the prompts ${PROMPTS.map((a) => `\`${a}\``).join(' and ')} in ai-prompts/.`,
    'Never run python, pip, uv or npm on the host for a project.',
  ].join(' ');
}

export function register(api: PluginApi): void {
  api.addAssistantContext(assistantContext);
}
