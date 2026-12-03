---
name: superset-scenarios
description: The phrases of the Superset step pack (@webship-js/superset-steps) for webship-js scenarios of an Apache Superset project built in the container-based Webship Workspace (DDEV by default) with cmd-superset-project.sh — signing in and out, its lists, a database connected, a dataset, a chart in Explore and its results, a dashboard's charts, rows and filters, SQL Lab, and its REST API. Use when writing or fixing a feature for such a project, or when a step about Superset does not match.
---

# Scenarios for a Superset project

Superset draws everything in the browser after the page has loaded: a list fills in, each chart of a dashboard loads
on its own ("Waiting on …"), a chart drawn by ECharts is a canvas with its values out of the page, and a filter applied
loads every chart again. The pack's steps do what a person does and read what a person reads, by roles, names and
texts, and wait on the platform's own answers, never for a fixed time. The workspace is container-based (DDEV by
default). Its phrases say "the data exploration
platform", never the product's name. With the builder's `--with-shop`, the project has the step pack's shop: the
connection "Webship shop", the dataset `orders` (25 orders: north 12, south 8, east 5; Notebook 10, Pencil 9, Backpack
6), the charts "Orders by region" (a bar chart), "All orders" (a Big Number), "Orders by product" (a Table) and the
dashboard "Webship shop" with a filter "Region". The pack's own features on it are its examples: `examples/dashboard.feature` (a dashboard, its charts and its
filter), `examples/explore.feature` (a chart made, read, saved and deleted) and `examples/sql-lab.feature` (queries
and their rows), `examples/lists.feature` (the lists), `examples/databases.feature` (a database connected and a
dataset made, both deleted again) and `examples/api.feature` (the REST API).

## The book

For any automated functional testing in this work (a Gherkin feature, a step definition, choosing a
step, a test run and its failures), read the book *Automated Functional Testing Recipes* first.

- **Where.** Use the first that exists: `.claude/automated-functional-testing-recipes/` in the project,
  `~/.claude/automated-functional-testing-recipes/` (installed by webship/webship-js-ai-agent,
  webship/webship-js-skills or webship/ai-agents), or
  https://github.com/webship/webship-js-ai-agent/tree/2.0.x/automated-functional-testing-recipes
- **How.** Its `README.md` first, then the chapter that matches the task (one file per chapter,
  named by its subject), not the single complete file.
- **Which wins.** The installed webship-js package and the step pack are the source of truth for
  step phrasing. When they differ from the book, follow them and say so.
- **For Superset.** Start with `ch27-testing-spa.md` (pages drawn in the browser after they load),
  `ch11-api-testing-recipes.md` (its REST API) and `ch44-javascript-and-friendly-errors.md` (the browser's errors,
  and the ones a stock Superset logs let through).

## Keeping a suite green

Rules that keep a suite green twice in a row:

- What a scenario makes, it deletes in the same scenario: a chart before its dataset, a dataset before its database.
- A dataset a scenario makes is of a table no other dataset has (the chart page picks a dataset by its table's name).
- A canvas chart's values: `the chart "…" should show the rows:` (its "View as table"), or in Explore `the chart's
  results should show:`. A Big Number's or a Table's text: `the chart "…" should show "…"`.
- Passwords never go in a feature: the database step names the environment variable that holds it (`password from`).

## The phrases

24 step definitions; each has five examples in its JSDoc block.

### `superset-session.steps.js` (4)

- `Given I am signed in to the data exploration platform as "<account>"`: the sign-in form, after signing out whoever
  was signed in.
- `When I sign out of the data exploration platform`: "Settings", then "Logout".
- `Then I should see the data exploration platform's sign-in form`
- `Then the data exploration platform's version should be "<version>"`: the menu's "Version: …", whole (`6.1.0`) or
  its start (`6.1`).

### `superset-lists.steps.js` (2)

- `Then the <databases|datasets|charts|dashboards> list should show "<name>"` (or `should not show`): a database by
  its name, a dataset by its table's, a chart or a dashboard by its title.
- `When I delete the <database|dataset|chart|dashboard> "<name>"`: its row's delete button, `Type "DELETE" to
  confirm`, Delete. A chart goes before its dataset, a dataset before its database.

### `superset-data.steps.js` (2)

- `When I connect the PostgreSQL database "<display name>" with:` a table of `host`, `port`, `database`, `username`
  and `password from` (the environment variable that holds the password).
- `When I add the dataset of the table "<table>" in the schema "<schema>" of the database "<database>"`

### `superset-explore.steps.js` (5)

- `When I start a "<chart type>" chart of the dataset "<dataset>"`: `/chart/add`, the dataset (each option says its
  database and schema), the type's tile ("Bar Chart", "Table", "Big Number" …), "Create new chart".
- `When I set the chart's "<control>" to "<value>"`: a column, a saved metric (`COUNT(*)`) or an aggregate of a
  column (`SUM(price_cents)`); a control that takes several gets one more.
- `When I update the chart`: "Create chart" or "Update chart", and its data.
- `Then the chart's results should show:` the Results tab's rows.
- `When I save the chart as "<name>"`

### `superset-dashboards.steps.js` (6)

- `When I open the dashboard "<title>" from the dashboards list`: from the dashboards list; every chart drawn.
- `Then the dashboard should show the chart "<title>"`
- `Then the chart "<title>" should show "<text>"`
- `Then the chart "<title>" should show the rows:` a Table chart's own rows; any other chart's through "View as
  table".
- `When I filter the dashboard's "<filter>" by "<value>"`
- `When I clear the dashboard's filters`

### `superset-sqllab.steps.js` (3)

- `When I run the query "<SQL>" on the database "<database>"`
- `Then the query's results should show:`
- `Then the query should return <n> rows` (or `1 row`)

### `superset-api.steps.js` (2)

- `Given I am signed in to the data exploration platform's API as "<account>"`: its JWT on every later request of
  webship-js's API steps, and as the placeholder `{{access_token}}`.
- `Then the data exploration platform's API should list the <database|dataset|chart|dashboard> "<name>"` (or `should
  not list`).

