# ikigai-ui screen fixtures

`emacs.json` and `screens/*.json` are copied unchanged from ikigai-ui at the commit in
`UPSTREAM_COMMIT`. Refresh them with `scripts/update-ui-fixtures.sh FULL_COMMIT_SHA`
(requires `gh`, `curl`, and network access). The script replaces the exported screens.

`dashboard.json` is a hand copy of the contact-dashboard view; there is no exported screen for it.
