# ikigai-ui screen fixtures

Two ikigai-ui screens as model JSON (`kind`, `properties`, `children`), saved so that every face
under test reads the same input: `ikigai-ui.el` here, and the EGFX experiment (ledger #5393).

| File | Screen in the ikigai-ui demo | Kinds |
|---|---|---|
| `contact.json` | `demo/screens/contact.outline`: the form generated from `urn:iki:uidemo:contact`'s contract, and a reference to the inbox | group, form, field, choice, option, button, reference |
| `dashboard.json` | the `contact-dashboard` lens over `urn:iki:ui:example:graph:contact` | group, heading, table, link, text |

They were transcribed by hand, on 2026-12-28, from ikigai-ui `main`: the outline above and the
rendered snapshots `demo/tests/snapshots/contact.html` and `demo/tests/snapshots/workspace.html`,
using the property names in `assets/kind/*.ttl` and `assets/example/*.json`. They were not
fetched from a running demo host (`urn:iki:ui:face:target:{target}:screen:{screen}`), so a
difference between the served JSON and these files is possible. Two known differences:

- `contact.json` keeps the `reference` node unresolved, as the screen says it. A host resolves
  it to the inbox or to its fallback text before a face sees it.
- `dashboard.json`'s heading is the lens's view label, which the HTML shows as a sentence
  ("… holds 1 of 1 selected"), not as a heading.
