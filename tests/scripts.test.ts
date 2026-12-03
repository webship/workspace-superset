import test from 'node:test';
import assert from 'node:assert';
import fs from 'fs';
import os from 'os';
import path from 'path';
import zlib from 'zlib';
import { spawnSync } from 'child_process';

// Compiled, these tests run from dist/tests, so the package root is one folder further up.
const PKG = fs.existsSync(path.join(__dirname, '..', 'package.json')) ? path.join(__dirname, '..') : path.join(__dirname, '..', '..');
const FUNCTIONS = path.join(PKG, 'scripts', 'functions', 'fun-superset.sh');
const STAND_INS = path.join(PKG, 'tests', 'fixtures', 'stand-ins.sh');
const read = (f: string) => fs.readFileSync(path.join(PKG, f), 'utf8');
const tmp = (name: string) => fs.mkdtempSync(path.join(os.tmpdir(), `superset-${name}-`));
const DIGEST = 'docker.io/library/postgres@sha256:f9cf3e1f0066f0eb0c48707d864f0ac5941e9ff454a072077d97a4d278d07d73';
const IMAGE_6 = 'docker.io/apache/superset@sha256:16b50bbef6648912a79e3293d418fefa743ce555d36c5af6b85d859119ed7f88';
const PIXEL = (v: string) => `Loading the image 'https://apachesuperset.gateway.scarf.sh/pixel/0d3461e1-abb1-4691-a0aa-5ed50de66af0/${v}//null' violates the following Content Security Policy directive: "img-src 'self' blob: data:". The action has been blocked.`;

// The cucumber.js webship-js 2.0.19 scaffolds (bin/init-webship.js), as far as the testing hook reads it.
const SCAFFOLD = `module.exports = {
  default: {
    timeout: 30000,
    requireModule: ['tsx/cjs'],
    require: [
      'node_modules/webship-js/tests/step-definitions/**/*.js',          // Webship-js core step definitions.
      'tests/step-definitions/**/*.js',                                  // Your custom step definitions.
    ],
    paths: ['tests/features/**/*.feature'],
    worldParameters: {
      launchUrl: process.env.LAUNCH_URL || 'http://localhost:8080',
      selectors: {
        css: {},
      },
    },
  },
};
`;

/** Run bash with the stand-ins and the plugin's functions sourced; every call of a stand-in is written to LOG. */
function bash(script: string, env: Record<string, string> = {}) {
  const dir = tmp('run');
  const log = path.join(dir, 'calls.log');
  const r = spawnSync('bash', ['-c', `source ${STAND_INS}\nsource ${FUNCTIONS}\n${script}`], { encoding: 'utf8', cwd: env.CWD || dir, env: { ...process.env, LOG: log, ...env } });
  const calls = fs.existsSync(log) ? fs.readFileSync(log, 'utf8') : '';
  return { status: r.status, stdout: r.stdout, stderr: r.stderr, calls, dir };
}

/** A project folder with the testing stack scaffolded, and the tooling folder the installer would have filled. */
function project(kind: 'superset' | 'drupal', line = '', scaffold = SCAFFOLD) {
  const root = tmp('plugin');
  const dir = path.join(root, 'dev', 'bi1');
  fs.mkdirSync(path.join(dir, '.ddev'), { recursive: true });
  fs.writeFileSync(path.join(dir, '.ddev', 'config.yaml'), `name: bi1\ntype: ${kind === 'drupal' ? 'drupal11' : 'generic'}\n`);
  if (kind === 'superset') {
    fs.writeFileSync(path.join(dir, '.ddev', 'config.superset.yaml'), '# Superset in this project.\n');
    if (line) { fs.mkdirSync(path.join(dir, '.webship-superset')); fs.writeFileSync(path.join(dir, '.webship-superset', 'line'), `${line}\n`); }
  }
  fs.writeFileSync(path.join(dir, 'cucumber.js'), scaffold);
  fs.writeFileSync(path.join(dir, 'package.json'), JSON.stringify({ name: 'bi1', devDependencies: { 'webship-js': '^2.0.20' } }, null, 2));
  const scripts = path.join(root, 'core', 'scripts');
  fs.mkdirSync(path.join(scripts, 'plugins', 'superset'), { recursive: true });
  fs.copyFileSync(path.join(PKG, 'testing', 'site.feature'), path.join(scripts, 'plugins', 'superset', 'site.feature'));
  return { root, dir, scripts };
}

/** The cucumber.js of a project as node loads it, with the given environment. */
function loadConfig(file: string, env: Record<string, string> = {}) {
  const r = spawnSync(process.execPath, ['-e', 'process.stdout.write(JSON.stringify(require(process.argv[1])))', file], { encoding: 'utf8', env: { ...process.env, ...env } });
  assert.strictEqual(r.status, 0, r.stderr);
  return JSON.parse(r.stdout);
}

/** An installed plugin's machine folder, for a build. */
function installed(root: string) {
  const into = path.join(root, 'core', 'scripts', 'plugins', 'superset');
  fs.mkdirSync(into, { recursive: true });
  fs.copyFileSync(path.join(PKG, 'scripts', 'docker-compose.superset.yaml'), path.join(into, 'docker-compose.superset.yaml'));
  for (const f of fs.readdirSync(path.join(PKG, 'scripts', 'superset'))) fs.copyFileSync(path.join(PKG, 'scripts', 'superset', f), path.join(into, f));
  return path.join(root, 'core', 'scripts');
}

test('the default account: Superset\'s admin, with the workspace\'s password', () => {
  const r = bash('set_superset_users ; echo "${users[*]}|${user_admin_name}|${user_admin_role}"');
  assert.strictEqual(r.stdout.trim(), 'admin|admin|Admin');
});

test('the testing hook adds the step pack, the admin, the line\'s console errors, the address and a first feature, once', () => {
  const { dir, scripts } = project('superset', '6.1.0');
  const r = bash(`testing_configure_superset ${dir}`, { WORKSPACE_SCRIPTS: scripts, PROJECT_NAME: 'bi1' });
  assert.strictEqual(r.status, 0, r.stderr + r.stdout);
  assert.strictEqual(JSON.parse(fs.readFileSync(path.join(dir, 'package.json'), 'utf8')).devDependencies['@webship-js/superset-steps'], '^2.0.0');
  const config = loadConfig(path.join(dir, 'cucumber.js')).default;
  assert.ok(config.require.includes('node_modules/@webship-js/superset-steps/tests/step-definitions/*.js'));
  assert.deepStrictEqual(Object.keys(config.worldParameters.users), ['admin']);
  assert.strictEqual(config.worldParameters.launchUrl, 'https://bi1.ddev.site');
  const re = new RegExp(config.worldParameters.javascript.ignore);
  assert.ok(re.test(PIXEL('6.1.0')), 'the blocked pixel of its line is let through');
  assert.ok(re.test('A bad HTTP response code (404) was received when fetching the script.'), 'and 6.1\'s service worker');
  assert.ok(!re.test(PIXEL('5.0.0')), 'not another line\'s pixel');
  assert.ok(!re.test('Uncaught TypeError: x is undefined'), 'nor an error of the page\'s own');
  const feature = fs.readFileSync(path.join(dir, 'tests', 'features', 'site.feature'), 'utf8');
  assert.match(feature, /version should be "6\.1\.0"/);
  const again = bash(`testing_configure_superset ${dir}`, { WORKSPACE_SCRIPTS: scripts, PROJECT_NAME: 'bi1' });
  assert.strictEqual(again.status, 0);
  assert.doesNotMatch(again.stdout, /cucumber\.js:|package\.json:|site\.feature/, 'a second run adds nothing');
});

test('on 5.0.0 the testing hook lets 5.0\'s own console error through, and not 6.1\'s', () => {
  const { dir, scripts } = project('superset', '5.0.0');
  assert.strictEqual(bash(`testing_configure_superset ${dir}`, { WORKSPACE_SCRIPTS: scripts, PROJECT_NAME: 'bi1' }).status, 0);
  const re = new RegExp(loadConfig(path.join(dir, 'cucumber.js')).default.worldParameters.javascript.ignore);
  assert.ok(re.test(PIXEL('5.0.0')));
  assert.ok(re.test("Loading the font 'data:font/woff2;charset=utf-8;base64,d09G...AA=' violates the following Content Security Policy directive: \"default-src 'self'\". Note that 'font-src' was not explicitly set, so 'default-src' is used as a fallback. The action has been blocked."));
  assert.ok(!re.test('A bad HTTP response code (404) was received when fetching the script.'));
});

test('the testing hook waits for the testing stack, and leaves any other project alone', () => {
  const { dir, scripts } = project('drupal');
  const r = bash(`testing_configure_superset ${dir}`, { WORKSPACE_SCRIPTS: scripts });
  assert.strictEqual(r.status, 0);
  assert.strictEqual(r.stdout, '');
  const s = project('superset');
  fs.rmSync(path.join(s.dir, 'cucumber.js'));
  assert.strictEqual(bash(`testing_configure_superset ${s.dir}`, { WORKSPACE_SCRIPTS: s.scripts }).status, 1);
});

test('the settings: a secret key, a database password and a reader\'s password of the project\'s own, kept by a later build, that only you can read', () => {
  const dir = tmp('env');
  const r = bash(`superset_write_env ${dir} && cat ${dir}/.webship-superset/env ${dir}/.webship-superset/postgres.env`);
  assert.strictEqual(r.status, 0, r.stderr);
  const first = r.stdout;
  assert.match(first, /^SUPERSET_SECRET_KEY=\S{40,}$/m);
  assert.match(first, /^SUPERSET_META_HOST=postgres$/m);
  assert.match(first, /^SUPERSET_ADMIN_PASSWORD=dD\.123123ddd$/m);
  assert.match(first, /^POSTGRES_DB=superset$/m);
  const pass = (first.match(/^POSTGRES_PASSWORD=(.+)$/m) || [])[1];
  assert.ok(pass && first.includes(`SUPERSET_META_PASSWORD=${pass}`), 'Superset reaches its PostgreSQL with its password');
  assert.strictEqual(fs.statSync(path.join(dir, '.webship-superset')).mode & 0o777, 0o700);
  assert.strictEqual(fs.statSync(path.join(dir, '.webship-superset', 'env')).mode & 0o777, 0o600);
  assert.strictEqual(bash(`superset_write_env ${dir} && cat ${dir}/.webship-superset/env ${dir}/.webship-superset/postgres.env`).stdout, first, 'a later build keeps them');
});

test('on DDEV: Superset\'s service and PostgreSQL\'s from the plugin\'s compose file, the line\'s image and PostgreSQL by digest, and the mark', () => {
  const root = tmp('ddev');
  const scripts = installed(root);
  const dir = path.join(root, 'p');
  fs.mkdirSync(dir);
  const r = bash(`superset_write_ddev_config ${dir} 6.1.0`, { WORKSPACE_SCRIPTS: scripts });
  assert.strictEqual(r.status, 0, r.stdout);
  assert.strictEqual(fs.readFileSync(path.join(dir, '.ddev', '.env'), 'utf8'), `SUPERSET_IMAGE=${IMAGE_6}\nSUPERSET_POSTGRES_IMAGE=${DIGEST}\n`);
  assert.ok(fs.existsSync(path.join(dir, '.ddev', 'docker-compose.superset.yaml')));
  assert.match(fs.readFileSync(path.join(dir, '.ddev', 'config.superset.yaml'), 'utf8'), /^# line: 6\.1\.0$/m);
  assert.strictEqual(bash(`superset_is_project ${dir}`).status, 0);
});

test('a new project on DDEV: the image\'s files, a generic project without DDEV\'s db, the settings, started and checked, with the shop on asking', () => {
  const root = tmp('build');
  const scripts = installed(root);
  fs.mkdirSync(path.join(root, 'dev'));
  const r = bash('superset_build', { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'bi1', INSTALL: 'yes', WITH_SHOP: 'yes', LINE: '5.0.0' });
  assert.strictEqual(r.status, 0, r.stdout + r.stderr);
  const dir = path.join(root, 'dev', 'bi1');
  for (const f of ['Dockerfile', 'superset_config.py', 'create_admin.py', 'shop.py']) assert.ok(fs.existsSync(path.join(dir, 'superset-image', f)), f);
  assert.match(r.calls, /ddev config --project-type=generic --webserver-type=generic --docroot= --project-name=bi1 --omit-containers=db --auto/);
  assert.match(r.calls, /ddev start -y/);
  assert.match(r.calls, /ddev exec -s superset -d \/ curl -fsS -o \/dev\/null http:\/\/127\.0\.0\.1:8088\/health/);
  assert.match(r.calls, /ddev exec -s superset -d \/ python \/app\/site\/shop\.py/);
  assert.strictEqual(fs.readFileSync(path.join(dir, '.webship-superset', 'line'), 'utf8').trim(), '5.0.0');
});

test('a line the builder is not proven with, a bad project name or an unproven runtime stop the build before anything is made', () => {
  const root = tmp('stop');
  fs.mkdirSync(path.join(root, 'dev'));
  for (const env of [{ LINE: '4.1.0' }, { PROJECT_NAME: 'Bad_Name' }] as Record<string, string>[]) {
    const r = bash('superset_build', { WORKSPACE_SCRIPTS: installed(root), WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'bi1', ...env });
    assert.strictEqual(r.status, 1);
    assert.match(r.stdout, /Nothing was changed/);
    assert.doesNotMatch(r.calls, /drop_database|ddev config/);
  }
  const r = bash('runtime_of() { echo lando ; } ; superset_build', { WORKSPACE_SCRIPTS: installed(root), WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'bi1' });
  assert.strictEqual(r.status, 1);
  assert.match(r.stdout, /not proven for it yet/);
});

for (const rt of ['docker', 'podman']) {
  test(`on ${rt}: Superset's image built from its files by ${rt}, the stack, PostgreSQL pinned as a service, gunicorn served`, () => {
    const root = tmp(rt);
    const scripts = installed(root);
    fs.mkdirSync(path.join(root, 'dev'));
    const stubs = `runtime_of() { echo ${rt} ; } ; rt_url() { echo http://127.0.0.1:8600 ; } ; rt_claim() { echo "rt_claim $*" >> "$LOG" ; } ; rt_stack() { echo "rt_stack $*" >> "$LOG" ; } ; rt_service() { echo "rt_service $*" >> "$LOG" ; } ; rt_serve() { echo "rt_serve $*" >> "$LOG" ; } ;`;
    const r = bash(`${stubs} superset_build`, { WORKSPACE_SCRIPTS: scripts, WORKSPACE_ROOT: root, doc_name: 'dev', PROJECT_NAME: 'bi1' });
    assert.strictEqual(r.status, 0, r.stdout + r.stderr);
    assert.match(r.calls, new RegExp(`^${rt} build --build-arg SUPERSET_IMAGE=${IMAGE_6.replace(/[.]/g, '\\.')} -t superset-bi1:6\\.1\\.0 \\.$`, 'm'));
    assert.match(r.calls, /^rt_claim superset$/m);
    assert.match(r.calls, /^rt_stack image superset-bi1:6\.1\.0$/m);
    assert.match(r.calls, new RegExp(`^rt_service postgres ${DIGEST.replace(/[.]/g, '\\.')} --port 5432 --env-file \\.webship-superset/postgres\\.env --volume /var/lib/postgresql/data$`, 'm'));
    assert.match(r.calls, /^rt_serve 8088 .*superset db upgrade && python \/app\/site\/create_admin\.py && superset init && exec gunicorn /m);
    assert.doesNotMatch(r.calls + r.stdout, /ddev\.site/);
  });
}

test('Backup: pg_dump\'s custom format, checked; a gzipped SQL dump for a .sql.gz, checked to its end; a dump that fails leaves no file', () => {
  const dir = tmp('dump');
  let r = bash('superset_export_db db.dump', { CWD: dir });
  assert.strictEqual(r.status, 0, r.stderr);
  assert.match(r.calls, /pg_dump -U postgres -Fc --no-owner --no-privileges superset/);
  r = bash('superset_export_db db.sql.gz', { CWD: dir });
  assert.strictEqual(r.status, 0, r.stderr);
  assert.match(zlib.gunzipSync(fs.readFileSync(path.join(dir, 'db.sql.gz'))).toString(), /dump complete/);
  for (const [fail, file] of [['dump', 'bad.dump'], ['short', 'bad.sql.gz']]) {
    r = bash(`superset_export_db ${file}`, { CWD: dir, FAIL: fail });
    assert.strictEqual(r.status, 1);
    assert.ok(!fs.existsSync(path.join(dir, file)), `${file} is not left`);
  }
});

test('Restore: the dump checked, restored into a database of its own, put in superset\'s place in one step, and the workers started again', () => {
  const dir = tmp('restore');
  fs.writeFileSync(path.join(dir, 'db.dump'), 'PGDMP\u0001fake');
  const r = bash('superset_import_db db.dump', { CWD: dir });
  assert.strictEqual(r.status, 0, r.stderr + r.stdout);
  assert.match(r.calls, /CREATE DATABASE superset_restore/);
  assert.match(r.calls, /pg_restore -U postgres -d superset_restore/);
  assert.match(r.calls, /ALTER DATABASE superset RENAME TO superset_before_restore/);
  assert.match(r.calls, /kill -HUP/);
  for (const fail of ['list', 'restore', 'swap']) {
    const f = bash('superset_import_db db.dump', { CWD: dir, FAIL: fail });
    assert.strictEqual(f.status, 1, fail);
    assert.doesNotMatch(f.calls, /DROP DATABASE superset_before_restore/, `${fail}: the old database stays`);
  }
  fs.writeFileSync(path.join(dir, 'x.txt'), 'not a dump');
  assert.strictEqual(bash('superset_import_db x.txt', { CWD: dir }).status, 1);
});

test('the first feature names no product or platform in the words of a step', () => {
  const feature = read('testing/site.feature');
  const steps = feature.split('\n').filter((l) => /^\s*(Given|When|Then|And|But) /.test(l));
  assert.ok(steps.length >= 4);
  for (const s of steps) assert.doesNotMatch(s, /superset/i, s);
});
