> Historical experiment notes from PR 10. The upstream descriptor and exported screens now exist; see `test/fixtures/ui/README.md` and the repository README for current behavior. The former contact fixture and the one-line field claim below are historical.

# Finding: ikigai-ui screens as Emacs text (ledger #5386)

An experiment, not a feature. `ikigai-ui.el` draws two ikigai-ui demo screens from saved
model JSON (`test/fixtures/ui/`) as plain text in an Emacs buffer and submits one form to a
target the host supplies. CI evidence: run
[52348626116](https://github.com/ikigai-rs/ikigai-emacs/actions/runs/52348626116), with 15 of 15
ERT tests passing on Emacs 29.4 and 30.1, including a real `emacs -nw` run.

## Answer: continue, narrowly

The text face is cheap, works in a terminal frame and from the keyboard alone, and puts every
word of both screens in the buffer, where a speech tool can read it. It is worth keeping as the
face that always works. Kinds beyond these two screens, especially `visual` and `scene`, need a
decision in ikigai-ui before they can be more than their words. Keeping a third face in step is
mostly a question of ikigai-ui publishing its kinds and fixtures as data. Each kind costs a few
lines of Lisp.

## Kinds

Lines are non-blank, non-comment lines of Lisp in `ikigai-ui.el`, the kind's drawer plus the
helpers only it uses, counted at the head of this pull request. Docstrings count. Shared code:
reading and properties 26, dispatch, the paragraph helper and the unknown-kind rule 19, the
buffer, mode and entry points 32, the drawer table 13, state 7. Whole file: 250.

| Kind | Screen | Maps | What it loses | Lines |
|---|---|---|---|---|
| group | both | Cleanly | Its label is a visible line, where HTML makes it a region name (`aria-label`). | 5 |
| heading | dashboard | With loss | Its level. It is a line in Emacs's own `bold` face, which speech does not announce. | 3 |
| text | both | Cleanly | Nothing. It is filled to `fill-column`. | 3 |
| link | dashboard | Cleanly | Nothing in the text. The href is in `help-echo`, and the host's `:follow` decides what opening it does. | 15 |
| table | dashboard | With loss | Header association. The words are aligned into columns, and a line says the caption and the size ("2 columns, 4 rows"), but a speech tool reading the text gets no column or row header for a cell. The `header` property is not drawn. | 30 |
| form | contact | Cleanly | Nothing the person sees. It is drawn as "Form: label", then its description. `action`, `method`, `resource` and `verb` are never read: by design, the host gives the target. | 8 + 24 (submit) |
| field | contact | With loss | `type` is reduced to one line or several (`textarea`). The value's type, e.g. email, is not checked. `error` is not drawn. "(required)" is a word. | 9 + 19 (label, description, remember; shared with choice) |
| choice | contact | With loss | The radio buttons read as `(*)` and `( )`. When the screen gives no value, the first option is chosen, as the HTML `select` does. | 19 |
| option | contact | Cleanly | Nothing, inside a choice. | 3 |
| button | contact | Cleanly | It reads as `[Submit]`. Outside a form it does nothing, and says so. | 11 |
| reference (no drawer) | contact | Through the unknown-kind rule | It shows `reference: <fallback>`. A host should resolve it before a face sees it. | 8 (shared rule) |

Not drawn, because neither screen uses them: `image`, `visual`, `scene`, `nav`, `list`,
`status` and the elements (`card`, `meter`, `rating`, …). Each falls to the unknown-kind rule
as its name and its words. Inline SVG was the plan for `visual`, but the model's `visual` has
only a `label` and a `description` (`assets/kind/visual.ttl`). There is nothing to draw an SVG
from, so in this face SVG waits on ikigai-ui saying what a visual's datum is.

## Keeping a third face in step

- **The kind list.** `ikigai-ui-drawers` is a hand-copied list. A new kind in ikigai-ui is
  safe, because it falls to the unknown-kind rule as its name and text, but it is not drawn
  well until someone writes a drawer: about 5 to 30 lines here. ikigai-ui's support matrix
  (`urn:iki:ui:support`) and target descriptors (`assets/target/*.json`) are the place to say
  what this face supports. An `emacs` descriptor there would let ikigai-ui apply its own
  fallbacks before Emacs sees a node, and would remove most of the per-kind decisions above.
- **The fixtures.** These were transcribed by hand from the demo's outline and HTML snapshots
  (see `test/fixtures/ui/README.md`). They drift unless ikigai-ui exports its demo screens as
  model JSON, for example a snapshot test that writes them. That export is the step that
  makes three faces (HTML, EGFX in #5393, text) testable against one input.
- **Properties.** Each new property a kind gains (`error`, `header`, …) is a choice for this
  face: draw it or say that it is lost. Each is 1 to 5 lines.

## What a speech tool would read

The buffer's text, exactly as the ERT tests print it in CI (trailing spaces trimmed). A screen
reader was not run: see the pull request's Accessibility table.

Contact screen, before typing:

```text
Contact

Form: Contact
Send us a message. Generated from a model, not written by hand: a
resource's contract, or an OpenAPI document (one projection of it); a
SHACL shape or a JSON Schema would serve the same way.

name (required):
  Who is writing.

email (required):
  Where to answer you.

topic (required):
  (*) question
  ( ) feedback
  ( ) support
  What it is about.

message (required):
  What you want to say.

[Submit]

reference: Recent messages are withheld: reading them needs the
submission read grant.
```

Dashboard screen:

```text
At a glance

The contact service at a glance

Table: Nodes by type, 2 columns, 4 rows
Type                        Count
Enumeration                 3
PropertyValueSpecification  4
Service                     1

3 of 4 fields are required.
```

Faults a listener would meet: a field's description comes after its input, where HTML ties it
to the input with `aria-describedby`; `(*)` and `( )` are read as punctuation, or not at all;
the group's label and the form's label both say "Contact"; a table cell is read without its
header.

## Not tried

- The served JSON. The fixtures were not fetched from a running demo host.
- A graphic frame. Only batch and terminal frames ran, so nothing here shows how widgets look
  under a theme.
- A form with hidden inputs (the workspace's `if-version` and `op`), and `error` properties
  coming back from a failed send.
