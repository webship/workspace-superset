# A first feature for a Superset project of the workspace, written by its plugin's testing setup: signing in and out,
# and the version of its line. The step pack (@webship-js/superset-steps) has more: its lists, a database, a chart in
# Explore, a dashboard and its filters, SQL Lab, the REST API. With the builder's --with-shop, the step pack's shop is
# there to read.
Feature: The project's Superset
  Its admin signs in and out, and the platform says its version.

  Scenario: Signed in, then out
    Given I am signed in to the data exploration platform as "admin"
    Then the data exploration platform's version should be "__LINE__"
    And the dashboards list should not show "No such dashboard"
    When I sign out of the data exploration platform
    Then I should see the data exploration platform's sign-in form
