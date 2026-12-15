# How to configure prerequisite checks (Voraussetzungsprüfungen)

A prerequisite check is a page that users see before they can create a
proposal from a template. They answer yes/no questions, mark a location on a
map and get a result. Only if nothing fails can they continue to the proposal
form, where the location is already filled in.

This guide covers:

1. [How the pieces fit together](#1-how-the-pieces-fit-together)
2. [Changing an existing check in the admin area (no deploy)](#2-changing-an-existing-check-in-the-admin-area-no-deploy)
3. [Adding a new check: "Bunter Gehweg" (code change and deploy)](#3-adding-a-new-check-bunter-gehweg)
4. [How the geodata must match the check](#4-how-the-geodata-must-match-the-check)
5. [Checklist and troubleshooting](#5-checklist-and-troubleshooting)

---

## 1. How the pieces fit together

| What | Where | Who changes it |
|---|---|---|
| Which checks exist, their criteria, default questions, geodata source | `config/prerequisite_checks.yml` | developer (deploy) |
| Geodata for development and demos | `config/prerequisite_checks/<folder>/*.geojson` | developer (deploy) |
| Default texts (check name, questions, criteria, result box) | `config/locales/custom/de/prerequisite_checks.yml` and `.../en/...` | developer (deploy) |
| Which template uses which check | Admin → **Vorlagen für Vorschläge** → edit template → "Voraussetzungsprüfung" | admin |
| Questions, question order, all texts of one check | Admin → **Seiteninhalt** → **Benutzerspezifische Inhaltsdatenblöcke** → block "Voraussetzungsprüfung: …" | admin |
| ArcGIS layer URLs of one check (replace the GeoJSON files) | Admin → **Einstellungen** → **Globale Einstellungen** → tab **Kartenkonfiguration** | admin |

Rules of precedence (what wins):

- **Questions and their order** come from the content block in the site's
  **default language** (German). If there is no such block, or it has no
  `questions:`, they come from `config/prerequisite_checks.yml`.
- **Texts** come from the content block in the user's language, then the
  default-language block, then the locale files.
- **Geodata** comes from the ArcGIS layer settings if
  "…ArcGIS-Layer mit Einschränkungen" is filled in, otherwise from the
  `store:` in `config/prerequisite_checks.yml`.

Nothing is stored in new database tables. Content blocks and settings are
standard Consul tables, so Consul updates are not affected.

The page itself, from top to bottom:

1. intro text
2. **"Fragen zu deinem Vorschlag"**: the questions, shown one at a time
   following `show_if`
3. **result box**: grey before the check, listing what will be checked;
   coloured after the check, with the buttons "Vorschlag für diesen Ort
   erstellen" (only if allowed) and "Andere Vorlage wählen"
4. map with a help text, then the button "Voraussetzungen prüfen"

---

## 2. Changing an existing check in the admin area (no deploy)

### 2.1 Get the current configuration

Admin → **Vorlagen für Vorschläge** → edit a template that uses the check.
Under "Voraussetzungsprüfung" open **"Fragen, Texte und Geodaten der Prüfung …
anpassen"**. It shows the steps and the complete current configuration as
text. Copy that text; it is a valid starting point.

### 2.2 Create the content block

Admin → **Seiteninhalt** → **Benutzerspezifische Inhaltsdatenblöcke** →
**Neuen Inhaltsblock erstellen**:

- **Name**: "Voraussetzungsprüfung: Mikro-Wald" (one entry per check)
- **Sprache**: Deutsch (the default language: this block defines the questions)
- **Inhalt**: the copied text, edited

Invalid content is rejected when you save, with a German error message that
names the line or the entry. A block that no longer fits (for example after a
criterion was removed in a later deploy) is ignored and the check falls back to
the defaults.

For English, create a second block with the same name and language English.
It may only **translate texts**. Its `show_if` and `stop_if` are ignored, and
its question ids must exist in the German block.

### 2.3 Format of the content block

Every key is optional. Missing texts fall back to the defaults.

```yaml
intro: "Text below the page title"
questions_title: "Heading above the questions"
location_help: "Help text above the map"

questions:                         # only in the default language: defines the flow
  - id: private_property           # lowercase letters, digits, _ ; unique
    text: "Soll der Vorschlag auf einem Privatgrundstück umgesetzt werden?"
  - id: is_owner
    text: "Bist du die Eigentümerin?"
    show_if: { private_property: ja }              # only shown if all answers match
  - id: owner_consent
    text: "Hat die Eigentümerin zugestimmt, …?"
    show_if: { private_property: ja, is_owner: nein }
    stop_if: nein                                  # this answer stops the check: fail
    stop_message: "Ohne Zustimmung … nicht veröffentlicht werden."
  - id: carpark
    text: "Liegt unter der Fläche eine Tiefgarage?"
    warn_if: ja                                    # this answer shows a hint, the check goes on
    warn_message: "Bitte sprich vor Beginn mit der Wasserbehörde."

criteria:                          # labels in the result box
  protected_area: "Schutzgebiete"                  # geodata criterion
  owner_consent: "Zustimmung der Eigentümerin"     # question with stop_if
  carpark: "Tiefgarage"                            # question with warn_if

result:                            # title and/or summary per status
  pending:                         # grey box before the check
    title: "Diese Voraussetzungen werden geprüft"
    summary: "Sobald du auf „Voraussetzungen prüfen“ klickst, prüfen wir:"
  pass:
    title: "Voraussetzungen erfüllt"
    summary: "An diesem Ort spricht nach unseren Daten nichts gegen deinen Vorschlag."
  warn:        { title: "…", summary: "…" }
  fail:        { title: "…", summary: "…" }
  unknown:     { title: "…", summary: "…" }   # location outside the area with data
  unavailable: { title: "…", summary: "…" }   # geodata could not be queried
```

Rules for questions:

- Answers are `ja`/`nein` (or `yes`/`no`).
- `show_if` may only refer to questions **above** it.
- A question with `stop_if` needs a `stop_message`. It becomes a criterion
  in the result box (label: `criteria: <question id>`, otherwise the question
  text). Before the check it is listed once the question is asked; after a
  successful check it is listed as "Erfüllt".
- A question with `warn_if` needs a `warn_message`. With that answer the
  message appears below the question as a yellow hint, and the next
  questions and the map follow as usual. In the result box the question is
  listed as "Hinweis" with the message, so the overall result is "Hinweis",
  and both buttons remain. Without that answer the question is not listed.
- A question may have `stop_if` and `warn_if`, but for different answers.
- Questions can be freely added, removed, reworded and reordered. **Geodata
  criteria cannot be added here.** They must exist in the geodata and in
  `config/prerequisite_checks.yml` (see section 4).

Text containing `: ` or starting with special characters must be in quotes.
If saving fails with "kein gültiges YAML", that is usually the reason.

### 2.4 Switch from test data to ArcGIS

Admin → **Einstellungen** → **Globale Einstellungen** → **Kartenkonfiguration**:

- "Voraussetzungsprüfung …: ArcGIS-Layer mit Einschränkungen": URL of the
  feature layer, e.g. `https://services6.arcgis.com/<org>/arcgis/rest/services/<service>/FeatureServer/0`
- "Voraussetzungsprüfung …: ArcGIS-Layer mit geprüftem Gebiet": URL of the
  coverage layer (optional)

Empty means the GeoJSON files from `config/prerequisite_checks.yml` are
used. The URL is not tested when saved. A wrong URL shows up on the check page
as "Prüfung derzeit nicht verfügbar", and users can still continue.

The key in `config/secrets.yml` (`arcgis_server_api_key`, otherwise
`arcgis_api_key`) is sent with each query. Public layers need none.

---

## 3. Adding a new check: "Bunter Gehweg"

Example: a new proposal template "Bunter Gehweg" (painting a sidewalk). The
check asks:

- whether the sidewalk stays walkable (otherwise stop);
- whether permanent paint is used, and if so, whether it is approved and
  slip-resistant (otherwise stop);
- **whether the marked location is on a footpath**: geodata criterion
  `footpath`, an **allowed area** (`rule: require`);
- **whether it is in a fire brigade access zone**: geodata criterion
  `fire_access`, a **blocked area** (`rule: exclude`), here only a note.

All texts and coordinates are fictional. This example was tested against the
code:
- a point on the footpath passes;
- a point on the roadway fails ("nicht auf dem Gehweg");
- a point on the footpath inside the access zone passes with a note;
- a point outside the area with data is "unknown";
- both stop questions fail the check.

A new check needs a code change and a deploy (steps 1–6), because it adds a
block name, settings and labels. After that, everything can be changed in the
admin area (step 7).

### Step 1: Geodata

Create `config/prerequisite_checks/bunter_gehweg/` with two files.

`coverage.geojson`: the area for which data exists:

```json
{
  "type": "FeatureCollection",
  "features": [
    {
      "type": "Feature",
      "properties": { "name": "Musterstraße (fiktiv)", "data_version": "2026-12-14" },
      "geometry": {
        "type": "Polygon",
        "coordinates": [[ [8.8000, 53.0780], [8.8100, 53.0780], [8.8100, 53.0800], [8.8000, 53.0800], [8.8000, 53.0780] ]]
      }
    }
  ]
}
```

`constraints.geojson`: all polygons of the check, of both criteria. The
footpaths along the south and north edge of the street, and an access zone
across the north footpath:

```json
{
  "type": "FeatureCollection",
  "features": [
    {
      "type": "Feature",
      "properties": { "criterion_id": "footpath", "data_version": "2026-12-14" },
      "geometry": {
        "type": "Polygon",
        "coordinates": [[ [8.8000, 53.0780], [8.8100, 53.0780], [8.8100, 53.0781], [8.8000, 53.0781], [8.8000, 53.0780] ]]
      }
    },
    {
      "type": "Feature",
      "properties": { "criterion_id": "footpath", "data_version": "2026-12-14" },
      "geometry": {
        "type": "Polygon",
        "coordinates": [[ [8.8000, 53.0799], [8.8100, 53.0799], [8.8100, 53.0800], [8.8000, 53.0800], [8.8000, 53.0799] ]]
      }
    },
    {
      "type": "Feature",
      "properties": { "criterion_id": "fire_access", "status": "warn", "data_version": "2026-12-14" },
      "geometry": {
        "type": "Polygon",
        "coordinates": [[ [8.8060, 53.0795], [8.8070, 53.0795], [8.8070, 53.0800], [8.8060, 53.0800], [8.8060, 53.0795] ]]
      }
    }
  ]
}
```

Result: latitude 53.0780–53.0781 (south) and 53.0799–53.0800 (north) are
footpath, everything between is roadway. Longitude 8.806–8.807 on the north
footpath is in the access zone.

- **Footpath polygons have no `status`.** For a `require` criterion that
  means "allowed". A special part of a footpath could still carry
  `"status": "warn"` (e.g. narrow, with a `message_key`) or `"fail"` (e.g.
  under construction).
- **The features contain no texts**, only codes. The messages come from
  `config/prerequisite_checks.yml` (step 2).

For production, publish the same two layers in ArcGIS and enter their URLs in
step 7 instead.

### Step 2: `config/prerequisite_checks.yml`

Add under `checks:` (next to `mikro_wald`):

```yaml
  bunter_gehweg:
    questions:
      - id: walkable
        show_if: {}
        blocking_answer: "no"
      - id: permanent_paint
        show_if: { walkable: "yes" }
        warning_answer: "yes"    # shows a hint, does not stop the check
      - id: approved_paint
        show_if: { walkable: "yes", permanent_paint: "yes" }
        blocking_answer: "no"
    criteria:
      footpath:
        rule: require            # polygons are allowed areas: the point must be inside one
        messages:
          outside:
            de: "Der markierte Ort liegt nicht auf einem Gehweg."
            en: "The marked location is not on a footpath."
      fire_access:
        rule: exclude            # polygons are blocked areas: the point must not be inside one
        messages:
          warn:
            de: "Hier ist eine Feuerwehrzufahrt. Die Gestaltung muss mit der Feuerwehr abgestimmt werden."
            en: "This is a fire brigade access zone. The design has to be agreed with the fire brigade."
    tolerance_m: 1
    store:
      type: geojson
      constraints: config/prerequisite_checks/bunter_gehweg/constraints.geojson
      coverage: config/prerequisite_checks/bunter_gehweg/coverage.geojson
```

- The key (`bunter_gehweg`): lowercase letters, digits and `_`. It cannot be
  renamed later without updating all templates, blocks and settings.
- **`rule` is required for every criterion.** Without it, or with a typo,
  the check does not load. See the table in section 4.
- `messages`: the text shown next to the criterion in the result, chosen by
  the feature's `message_key`, otherwise by the outcome (`fail`, `warn`,
  `pass`, and `outside` for a `require` criterion when the point is in none
  of its polygons). Without a matching message the result shows only
  "Nicht erfüllt"/"Hinweis"/"Erfüllt". Write every message in German **and**
  English (a spec checks this).
- In this file the answers must be **quoted** `"yes"`/`"no"`. Unquoted, YAML
  reads them as true/false. The keys here are `blocking_answer` and
  `warning_answer`, not `stop_if`/`warn_if` as in the content block.
- `blocking_answer` stops the check (text: `blocked` in the locale file).
  `warning_answer` only shows a hint and lists the question as "Hinweis" in
  the result (text: `warning` in the locale file). They must differ.
- Questions that several checks share can be defined once as a question
  set and combined. See "Reusing questions: question sets" below.
- `tolerance_m`: points this close to a polygon count as inside it, for all
  criteria of the check. For `require` criteria that is lenient (a pin 1 m
  next to the footpath still counts). For `exclude` criteria it is strict (1 m
  next to a blocked area already counts). Keep it small for narrow areas like
  footpaths.
- `store:` can also be `type: arcgis` with `constraints_url:` and
  `coverage_url:`. The admin setting from step 7 is more flexible.

### Reusing questions: question sets (optional)

Many checks ask the same questions (for example about private property).
Instead of copying them into every check, define them once under
`question_sets:` at the top of `config/prerequisite_checks.yml` and refer to
them from the checks. This uses standard YAML anchors (`&name`) and aliases
(`*name`).

**1. Define the sets** (above `checks:`):

```yaml
question_sets:
  property: &property_questions        # key "property", anchor "property_questions"
    - id: private_property
      show_if: {}
    - id: is_owner
      show_if: { private_property: "yes" }
    - id: owner_consent
      show_if: { private_property: "yes", is_owner: "no" }
      blocking_answer: "no"
  unsealing: &unsealing_questions
    - id: is_carpark
      show_if: {}
      warning_answer: "yes"
    - id: rettungsweg
      show_if: {}
      blocking_answer: "yes"
```

**2. Use them in a check.** There are three forms.

One set:

```yaml
checks:
  mikro_wald:
    questions: *property_questions
```

Several sets, one after the other:

```yaml
  abpflastern:
    questions: [*property_questions, *unsealing_questions]
```

Sets plus questions that only this check asks (list form, one entry per
line):

```yaml
  bunter_gehweg:
    questions:
      - *property_questions
      - id: walkable
        show_if: {}
        blocking_answer: "no"
```

The page shows the questions in exactly this order. A question's `show_if`
may refer to any question that comes before it, also in an earlier set (for
example `show_if: { private_property: "no" }` in the second set).

**Rules and pitfalls:**

- **Each set needs its own key and its own anchor.** If two sets have the
  same key (two times `property:`), YAML silently keeps only the last one.
- **Define a set before you use it.** An alias (`*name`) only works below
  its anchor (`&name`), so `question_sets:` must stay above `checks:`.
- **A question id may appear only once per check.** If two combined sets
  contain the same id, the check does not load ("question ids used more than
  once: …"). Move the shared question into its own set, or remove it from
  one of them.
- **A set is used as it is.** You cannot change a single question (for
  example its `show_if`) for one check. If a check needs a variant, define a
  second set with its own question ids.
- **Changing a set changes every check that uses it.** Check them all after
  editing a set.
- **Texts belong to the question id, not to the check.** The question texts
  (`text`, `blocked`, `warning` under
  `custom.prerequisite_checks.questions.<id>` in the locale files) are the
  same in every check that uses the question. For a different wording in one
  check, use that check's content block (section 2).
- **Content blocks don't use sets.** If a check's content block has
  `questions:`, it replaces the whole question list from this file,
  including all sets. The help box on the template form (section 2.1) always
  shows the combined list, so you can copy it as a starting point.
- **Apply the change:** in development the file is read on every request. In
  production, restart the server after editing it (step 6).

### Step 3: Labels: `config/locales/custom/de/prerequisite_checks.yml`

Add to the existing sections (keep the indentation of the file):

```yaml
de:
  admin:
    site_customization:
      content_blocks:
        content_block:
          names:
            prerequisite_check_bunter_gehweg: "Voraussetzungsprüfung: Bunter Gehweg"
  settings:
    prerequisite_checks:
      bunter_gehweg:
        constraints_url: "Voraussetzungsprüfung Bunter Gehweg: ArcGIS-Layer mit Einschränkungen"
        constraints_url_description: "URL des Layers mit allen Flächen, die kein Gehweg sind (criterion_id: footpath, status: fail). Leer: Testdaten aus config/prerequisite_checks.yml."
        coverage_url: "Voraussetzungsprüfung Bunter Gehweg: ArcGIS-Layer mit geprüftem Gebiet"
        coverage_url_description: "URL des Layers mit dem Gebiet, für das Gehwegdaten vorliegen."
  custom:
    prerequisite_checks:
      checks:
        bunter_gehweg: "Bunter Gehweg"
      questions:
        walkable:
          text: "Bleibt der Gehweg für Fußgänger*innen, Rollstühle und Kinderwagen jederzeit frei begehbar?"
          blocked: "Gehwege müssen frei begehbar bleiben. So kann der Vorschlag nicht umgesetzt werden."
        permanent_paint:
          text: "Soll dauerhafte Farbe verwendet werden (statt Straßenkreide)?"
          warning: "Dauerhafte Farbe muss vor dem Auftragen beim Amt für Straßen und Verkehr angemeldet werden."
        approved_paint:
          text: "Ist die Farbe rutschfest und für Gehwegbeläge zugelassen?"
          blocked: "Dauerhafte Farbe auf Gehwegen muss rutschfest und zugelassen sein."
      criteria:
        footpath: "Lage auf einem Gehweg"
        fire_access: "Feuerwehrzufahrt"
        walkable: "Gehweg bleibt frei begehbar"
        approved_paint: "Zugelassene, rutschfeste Farbe"
        permanent_paint: "Dauerhafte Farbe"
```

The same keys go into `config/locales/custom/en/prerequisite_checks.yml`
with English texts. The first three blocks are required (name in the
template dropdown, name of the content block, setting labels). Question and
criterion texts are defaults: the content block can override them, but the
locale files are the fallback when there is no block.

Question ids are shared between checks: `questions.<id>` and
`criteria.<id>` are the same for every check that uses that id. If two
checks need different texts for the same question, give the questions
different ids or set the texts in each check's content block.

### Step 4: `app/components/custom/admin/settings/map_tab_component.rb`

Add four lines next to the existing `i18n-tasks-use` comments, so the
translation test knows the setting labels are used:

```ruby
  # i18n-tasks-use t("settings.prerequisite_checks.bunter_gehweg.constraints_url")
  # i18n-tasks-use t("settings.prerequisite_checks.bunter_gehweg.constraints_url_description")
  # i18n-tasks-use t("settings.prerequisite_checks.bunter_gehweg.coverage_url")
  # i18n-tasks-use t("settings.prerequisite_checks.bunter_gehweg.coverage_url_description")
```

No other code changes are needed. The template dropdown, the content block
name and the settings are created from the YAML automatically.

### Step 5: Test

```bash
bin/rspec spec/i18n_spec.rb spec/lib/custom spec/requests/custom
```

`i18n_spec` currently reports 3 missing keys unrelated to the checks
(`admin.actions.confirm`, `admin.actions.destroy`,
`proposals.index.map_of_proposals`). Any further missing or unused key
points to a typo in step 3 or 4.

### Step 6: Deploy (or local dev)

- Create the two layer settings: `bin/rake settings:add_new_settings`.
  Consul's deploy runs this automatically.
- Restart the server. New locale keys and a changed
  `config/prerequisite_checks.yml` are only reliably picked up after a
  restart.
- No migrations.

### Step 7: Admin

1. Admin → **Vorlagen für Vorschläge** → **create** the template "Bunter
   Gehweg" (or edit it) → "Voraussetzungsprüfung": **Bunter Gehweg** → save.
2. Optional: a content block "Voraussetzungsprüfung: Bunter Gehweg" (German) for
   your own texts. The help box on the template form shows the current
   configuration to copy. A tested example:

   ```yaml
   intro: "Du möchtest einen Gehweg bunt gestalten? Beantworte ein paar Fragen und markiere die Stelle auf der Karte."
   questions_title: "Fragen zu deiner Gehweg-Gestaltung"
   location_help: "Klicke genau auf den Gehweg, den du gestalten möchtest. Grün markierte Flächen sind Gehwege."
   questions:
     - id: walkable
       text: "Bleibt der Gehweg für Fußgänger*innen, Rollstühle und Kinderwagen jederzeit frei begehbar?"
       stop_if: nein
       stop_message: "Gehwege müssen frei begehbar bleiben. So kann der Vorschlag nicht umgesetzt werden."
     - id: permanent_paint
       text: "Soll dauerhafte Farbe verwendet werden (statt Straßenkreide)?"
       show_if: { walkable: ja }
       warn_if: ja
       warn_message: "Dauerhafte Farbe muss vor dem Auftragen beim Amt für Straßen und Verkehr angemeldet werden."
     - id: approved_paint
       text: "Ist die Farbe rutschfest und für Gehwegbeläge zugelassen?"
       show_if: { walkable: ja, permanent_paint: ja }
       stop_if: nein
       stop_message: "Dauerhafte Farbe auf Gehwegen muss rutschfest und zugelassen sein."
   criteria:
     footpath: "Lage auf einem Gehweg"
     fire_access: "Feuerwehrzufahrt"
     walkable: "Gehweg bleibt frei begehbar"
     approved_paint: "Zugelassene, rutschfeste Farbe"
     permanent_paint: "Dauerhafte Farbe"
   result:
     pass:
       summary: "Die markierte Stelle liegt auf einem Gehweg. Dein Vorschlag kann erstellt werden."
   ```

3. For production data: the two ArcGIS URLs under **Kartenkonfiguration**.
4. Try it: `/proposals/select_template` → "Bunter Gehweg". With the example
   data, pan the map to latitude 53.079 / longitude 8.805 (Bremen). The
   footpaths are green, the access zone yellow. A click on the roadway
   between them fails; a click on a footpath passes, inside the access zone
   with a note.

---

## 4. How the geodata must match the check

A check reads two layers: **constraints** (the polygons of all its criteria)
and **coverage** (the area for which data exists). They can be GeoJSON files
or ArcGIS feature layers; the rules are the same.

### Two kinds of criteria: `rule` in `config/prerequisite_checks.yml`

Every criterion must say what its polygons mean:

| `rule` | Polygons are | Point in **no** polygon of the criterion | Point **in** a polygon | Example |
|---|---|---|---|---|
| `exclude` | blocked areas | **Erfüllt** | `"status": "fail"` → nicht erfüllt; any other or no status → Hinweis | protected area, utility lines, fire brigade access |
| `require` | allowed areas | **Nicht erfüllt** (message `outside`) | no status or `"pass"` → erfüllt; `"warn"` → Hinweis; `"fail"` → nicht erfüllt | footpath, public land |

One check can mix both kinds. On the map, `exclude` polygons are drawn red
(`fail`) or yellow; `require` polygons without a status are drawn green, and
the legend then shows "Erlaubte Fläche".

### Constraints layer: one feature per area

| Field | Required | Meaning |
|---|---|---|
| `criterion_id` | yes | Must be **exactly** one of the ids in `criteria:` of the check in `config/prerequisite_checks.yml` (same spelling, lowercase). Features with other ids do not affect the result. |
| `status` | depends | `exclude` criteria: `"fail"` (blocks) or `"warn"` (note). Anything else, including a missing status, counts as `"warn"`, so a typo never lets a proposal through. `require` criteria: leave it out (or `"pass"`) for normal allowed areas; `"warn"`/`"fail"` for special parts. |
| `message_key` | optional | Short code, e.g. `"water_protection"`. Picks the message under `criteria: <id>: messages: <message_key>` in `config/prerequisite_checks.yml`. Without it, or if that key is not listed there, the message for the outcome (`fail`/`warn`/`pass`) is used. |
| `data_version` | recommended | ISO date, e.g. `"2026-12-14"`. The result shows the newest value of the coverage area and all hit features as "Datenstand". Values are compared **as text**, so always use the same format. |
| geometry | yes | `Polygon` or `MultiPolygon`. GeoJSON: WGS84, coordinates as **[longitude, latitude]**. ArcGIS: any coordinate system; the query sends WGS84 and ArcGIS converts. |

How the result is computed for the marked point:

1. **Outside the coverage area**: every criterion is "Unbekannt" and the
   result is "Keine automatische Prüfung möglich". The proposal **can** still
   be created (manual review).
2. Inside: for each criterion in `criteria:`, the polygons of this
   `criterion_id` at the point (within `tolerance_m`) are looked up:
   - none → `exclude`: **Erfüllt**; `require`: **Nicht erfüllt** with the
     message `outside` (or `fail`);
   - one or more → the worst of their statuses (`fail` > `warn` > `pass`),
     as in the table above, with the message for that feature's
     `message_key` or for the outcome.
3. The overall result is the worst criterion: any `fail` → "Voraussetzungen
   nicht erfüllt", no button to create the proposal. Only `warn` → "Möglich,
   aber mit Einschränkungen". All met → "Voraussetzungen erfüllt".
4. Layer cannot be read (wrong URL, timeout after 3 s/5 s, ArcGIS error) →
   "Prüfung derzeit nicht verfügbar", proposal allowed.

Consequences:

- **"Keep away from X"** (protected area, utility lines): `rule: exclude`,
  polygons of X (buffered by the notebook if needed), status `fail` or `warn`.
- **"Must be on X"** (footpath, public land): `rule: require`, polygons of X
  without status. Always provide a coverage layer. Outside of it the result
  is "unknown" instead of "not on X".
- An `exclude` criterion without any polygon in the layer is always
  "Erfüllt", which is misleading if the notebook forgot it. A `require`
  criterion without polygons always fails, so that mistake shows up at once.
- **One constraints layer per check is recommended.** The map draws all
  features of the layer, including those of other checks, which would
  confuse users. Sharing one layer between checks only works if they use the
  same criteria.
- **Any number of features.** Thousands of polygons per layer, overlapping
  polygons and `MultiPolygon`s with holes are fine (tested with 20,000). With
  ArcGIS, only the features at the point are queried, and the map loads only
  the visible area. **GeoJSON files are embedded completely in the check
  page** for the map, so keep them small (test data, demos). Large datasets
  belong in ArcGIS.
- **Every `message_key` in the data should exist** under `messages:` of its
  criterion. An unknown key falls back to the status message and is logged as
  `[PrerequisiteChecks] <check>: no message "<key>" for criterion <id>`.

### Coverage layer

- One or more polygons; only `data_version` is read (and `name` for your own
  reference).
- Optional. Without a coverage layer the whole world counts as covered, so a
  location without constraints is always "Erfüllt". For "must be on X" rules
  that would let users pass anywhere outside your data, so always provide one.

### ArcGIS specifics

- The layer must support the REST `query` operation with point geometry
  (hosted feature layers do).
- Field names are case-sensitive: `criterion_id`, `status`, `message_key`,
  `data_version`.
- The map in the browser draws the layer with the public key from the page
  (meta tag `arcgis_api_key`). Restrict that key to your domain in ArcGIS.

---

## 5. Checklist and troubleshooting

New check:

- [ ] Geodata: constraints with `criterion_id`/`status`/optional `message_key`/`data_version` + coverage
- [ ] `config/prerequisite_checks.yml`: entry under `checks:` with quoted `"yes"`/`"no"`; every criterion with `rule: exclude` or `rule: require` and messages in de and en
- [ ] `config/locales/custom/de/prerequisite_checks.yml` and `en/`: check name, content block name, 4 setting labels, questions (text, blocked, warning), criteria
- [ ] `app/components/custom/admin/settings/map_tab_component.rb`: 4 `i18n-tasks-use` lines
- [ ] `bin/rspec spec/i18n_spec.rb spec/lib/custom spec/requests/custom`
- [ ] Deploy (runs `rake settings:add_new_settings`), restart
- [ ] Admin: select the check on the template; optional content block and ArcGIS URLs
- [ ] Entry in `custom_changes_log.md`

| Symptom | Cause |
|---|---|
| Check not in the template dropdown | Not under `checks:` in `config/prerequisite_checks.yml`, or server not restarted |
| Template list shows "Unbekannte Prüfung „…“" | The template has a check tag whose key does not exist (e.g. after a rename). Edit the template and choose a check |
| Content block name missing in the dropdown | Same as above. The block name is derived from the check key |
| "translation missing" on the page | Locale keys from step 3 missing or misspelled; restart after adding |
| Saving the content block fails | The error names the line or the entry. Usually quoting (`: ` in text), an id that is not lowercase, or `show_if` referring to a later question |
| Result shows only "Nicht erfüllt"/"Hinweis" without text | No message under `criteria: <id>: messages:` for the feature's `message_key` or status (see the Rails log) |
| An `exclude` criterion is always "Erfüllt" | `criterion_id` in the data does not exactly match the id in `criteria:` |
| Everything "Unbekannt" | Point outside the coverage area, or coordinates in the GeoJSON swapped (must be [longitude, latitude]) |
| "Prüfung derzeit nicht verfügbar" | Layer URL wrong or not reachable; details in the Rails log (`[PrerequisiteChecks]`) |
| Check page fails with "missing or unknown rule" | A criterion in `config/prerequisite_checks.yml` has no `rule:` or a typo (allowed: `exclude`, `require`) |
| Check page fails with "must be \"yes\" or \"no\" (quoted)" or "must be different" | `blocking_answer`/`warning_answer` not quoted, or both the same answer |
| Check page fails with "question ids used more than once" | Two combined question sets contain the same question id |
| A warning shows a general text instead of yours | No `warning:` for the question in the locale files (or `warn_message` in the content block) |
| Every point fails a `require` criterion | `criterion_id` in the data does not match, or the layer has no polygons of that criterion |

Further reading in the code:

- `config/prerequisite_checks.yml`: header comment
- `app/lib/custom/prerequisite_checks/block_config.rb`: content block format and validation
- `app/lib/custom/prerequisite_checks/runner.rb`: how the result is computed
