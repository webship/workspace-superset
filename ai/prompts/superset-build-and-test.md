Build an Apache Superset project in a sites folder, serve it with the step pack's shop, and prove it with webship-js.

The launch command below is for Claude Code, the default; the text between the triple quotes can be given to another AI CLI as it is.

```
claude --permission-mode bypassPermissions """
Build the Superset project named <name> in this sites folder, serve it and test it with webship-js
# ~/workspace/<dev|test|sandboxes|demos> · https://<name>.ddev.site · container-based (DDEV by default)
# the builder deletes a project of the same name first: stop if <name> is a project somebody still needs
# nothing on the host: no python, pip, uv or npm outside the project's containers
# a feature to write or a run to read: the book Automated Functional Testing Recipes first (its README.md, then the matching chapter), from .claude/automated-functional-testing-recipes/ in the project, ~/.claude/automated-functional-testing-recipes/ or https://github.com/webship/webship-js-ai-agent/tree/2.0.x/automated-functional-testing-recipes

1. bash cmd-superset-project.sh <name> --with-shop   (Superset 6.1.0, its PostgreSQL 17, its admin, the shop)
2. bash cmd-tools-testing.sh <name>   (webship-js, the Superset step pack, the admin, a first feature)
3. bash cmd-tools-testing.sh <name> --run, and read every failure from its message and hint
4. Add one scenario of your own for the shop's dashboard, from the skill superset-scenarios, and run it

Report the address, what ran, what passed, and what you changed.
"""
```
