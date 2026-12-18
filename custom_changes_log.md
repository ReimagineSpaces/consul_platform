Summary of Changes
All changes are in custom/ directories or custom config files — zero upstream files modified, zero database changes.

Files Created (8 new files):
File	Purpose
proposal.rb	Extends Proposal with template scopes (templates, not_templates, active_templates), uses a reserved tag proposal_template to identify templates, and uses retired_at for active/inactive toggle
proposals_controller.rb	Overrides the public ProposalsController — adds select_template action, modifies new to pre-fill from a template, excludes templates from the proposals index
proposal_templates_controller.rb	Full CRUD admin controller for managing templates (which are just Proposals with the special tag)
index.html.erb	Admin index listing all templates with image, title, tags, status, and actions
new.html.erb	Admin new template page
edit.html.erb	Admin edit template page
_form.html.erb	Shared form partial — uses existing translatable_form_for, Images::NestedComponent, etc.
select_template.html.erb	Public template selection page with cards (image + title + summary + "Create proposal" button) and a "Start blank" option
menu_component.rb	Adds "Proposal Templates" link to the admin sidebar, right after "Proposals"
proposal_templates.yml	English translations for all new UI text
proposal_templates.scss	Card styling for the template selection page
Files Modified (2 existing custom files):
File	Change
custom.rb	Added admin routes for proposal_templates and public select_template route
index.html.erb	Changed "Start proposal" buttons to link to select_template_proposals_path instead of new_proposal_path

How it works:
Admin goes to Admin → Proposal Templates → Create template → fills in title, summary, description, tags, and image → saves
Behind the scenes, a regular Proposal record is created with the special tag proposal_template
Templates are excluded from the public proposals list via the not_templates scope
User clicks "Start proposal" → goes to the template selection page → picks a template or starts blank
Picking a template redirects to new_proposal_path(template_id: X) which pre-fills the form fields
The user can edit all pre-filled fields and submits normally

Prerequisite checks for templates (2026-12-11)
No database changes. Templates opt in with the tag "check:<key>" (e.g. "check:mikro_wald"), set in Admin -> Proposal Templates.

Flow:
"Create proposal" on a template with a check -> /proposal_templates/:id/check
User answers yes/no questions one after the other (private property -> owner? -> owner consent?); "no consent" stops the check
User marks the location on a map that shows the constraint areas -> "Check prerequisites"
Result: pass / warn / fail / unknown (outside data) / unavailable (data service down) per criterion
If not "fail": "Create proposal for this location" -> proposal form prefilled from the template plus the map location
The proposal form only opens for such templates with a signed check token (valid 2 hours), so the check cannot be skipped by URL

Files:
config/prerequisite_checks.yml	Checks: questions, criteria, tolerance, data store (geojson for dev, arcgis for production)
config/prerequisite_checks/dummy/*.geojson	Dummy constraint and coverage areas around Bremen
app/lib/custom/prerequisite_checks*	Questionnaire, runner, GeoJSON and ArcGIS stores, token
app/controllers/custom/proposal_prerequisite_checks_controller.rb	Check page (show/create)
app/views/custom/proposal_prerequisite_checks/	Check page, question and location partials
app/components/custom/prerequisite_checks/result_component.*	Result display
app/assets/javascripts/custom/prerequisite_checks.js	Question path and map (independent of App.Map)
app/assets/stylesheets/custom/prerequisite_checks.scss	Styles
config/locales/custom/{de,en}/prerequisite_checks.yml	Texts, including the questions
Changed: proposals_controller.rb (token check, location prefill), proposal.rb (check tag hidden), select_template.html.erb (link + hint), routes, custom.js, admin tag help text
Specs: spec/lib/custom, spec/requests/custom, spec/system/custom


Fix custom map.js (2026-12-11)
custom/map.js replaced the whole App.Map object without the core helpers, so every map failed with "App.Map.cleanInvestmentCoordinates is not a function" (including the map in the proposal form).
It now wraps App.Map.initializeMap and only adds the ArcGIS layer toggle to maps inside an element with data-arcgis-feature-url (the proposals overview map).
Toggle label: config/locales/custom/{de,en}/proposals_map.yml. The "Run notebook" button only appears if the wrapper has data-notebook-trigger-url (no such endpoint exists yet).


Admin: choose the prerequisite check per template (2026-12-11)
Typing "check:<name>" into the tags had no visible effect when <name> was not a check defined in config/prerequisite_checks.yml, and editing a template removed the check tag.
Now: the template form has a "Voraussetzungsprüfung" dropdown listing the defined checks (stored as the internal tag "check:<key>", unknown keys are rejected), and the template list shows each template's check or flags an unknown one.
Files: app/models/custom/proposal.rb (prerequisite_check_key), admin controller (permitted param), admin _form and index, locales, spec/models/custom, spec/requests/custom/admin_proposal_templates_spec.rb


Admins configure checks without database changes (2026-12-11)
Questions, question flow and texts: content block "prerequisite_check_<key>" (Admin -> Site customization -> Content blocks), YAML text validated on save. The block in the default language defines the flow, blocks in other languages only translate. Missing or invalid blocks fall back to config/prerequisite_checks.yml and the locale files.
Geodata: settings "prerequisite_checks.<key>.constraints_url" / ".coverage_url" (Admin -> Settings -> Map). Empty = dummy GeoJSON from the YAML file. Settings are created by rake settings:add_new_settings (runs on deploy).
The template form shows a help box with the current configuration to copy into the content block.
Files: app/lib/custom/prerequisite_checks/block_config.rb, definition.rb (merges YAML, blocks, settings), app/models/custom/site_customization/content_block.rb (extra block names + validation), app/models/custom/setting.rb (new settings), app/components/custom/admin/settings/map_tab_component.rb, admin template _form, locales, specs in spec/lib/custom and spec/requests/custom

## Fix: map pin not visible on the prerequisite check page
Consul's layout.scss hides .map-marker pins unless they are inside an element with class "map". The check map container now has class "map prerequisite-check-map", so the chosen location shows a pin.
Files: app/views/custom/proposal_prerequisite_checks/_location.html.erb, spec/requests/custom/proposal_prerequisite_checks_spec.rb

## Prerequisite check: result box before and after the check, result texts in the content block
The result box sits between the questions and the map. Before the check it is neutral (grey) and lists what will be checked (stop questions once asked, geodata criteria) with an empty-circle symbol, without buttons. After the check it shows the result with "Vorschlag für diesen Ort erstellen" / "Andere Vorlage wählen". Changing an answer or moving the pin replaces an old result with the neutral box again (the create link would otherwise carry the old location). Stop questions answered the right way are listed as met in the result.
Content block "prerequisite_check_<key>" accepts an optional "result:" section with title/summary per status (pending, pass, warn, fail, unknown, unavailable); "criteria:" also accepts question ids (label of a stop question).
Files: app/components/custom/prerequisite_checks/result_component.*, app/views/custom/proposal_prerequisite_checks/show.html.erb, app/lib/custom/prerequisite_checks/{block_config,definition,runner}.rb, app/assets/javascripts/custom/prerequisite_checks.js, app/assets/stylesheets/custom/prerequisite_checks.scss, locales, specs
The questions have a heading ("Fragen zu deinem Vorschlag", same h2 style as the result box); content block key "questions_title" overrides it.

## Doc: prerequisite_checks_howto.md
How-to for configuring prerequisite checks (admin settings, content block format, adding a new check with the example "Bunter Gehweg", geodata contract).

## Prerequisite check: messages in config/prerequisite_checks.yml instead of the geodata
Features no longer carry message_de/message_en. Each criterion in config/prerequisite_checks.yml has "messages", per language, keyed by the feature's optional "message_key" or by its status (fail/warn). Geodata contract: criterion_id, status, optional message_key, data_version. The list form "criteria: [a, b]" still works (no messages). A spec checks that every message has de and en.
Files: app/lib/custom/prerequisite_checks/{definition,runner}.rb, config/prerequisite_checks.yml, config/prerequisite_checks/dummy/constraints.geojson, locales (setting descriptions), specs, prerequisite_checks_howto.md

## Prerequisite check: rule per criterion (exclude / require)
Every criterion in config/prerequisite_checks.yml must have "rule": exclude = polygons are blocked areas (point in none: pass; in one: fail, otherwise warn), require = polygons are allowed areas (point in none: fail with message "outside"; in one: pass when it has no status or "pass", otherwise warn/fail). Missing or unknown rule: the check does not load (error). The short list form "criteria: [a, b]" is no longer accepted. On the map, allowed areas are drawn green with legend entry "Erlaubte Fläche". Mikro-Wald criteria: rule: exclude.
Files: app/lib/custom/prerequisite_checks/{definition,runner}.rb, _location.html.erb, prerequisite_checks.js, prerequisite_checks.scss, config/prerequisite_checks.yml, locales (legend.allowed), specs, prerequisite_checks_howto.md (Bunter Gehweg now uses rule: require plus an exclude criterion)
## Prerequisite check: non-blocking warnings and combined question sets
Questions can have a warning answer: "warning_answer" in config/prerequisite_checks.yml (text: custom.prerequisite_checks.questions.<id>.warning) or "warn_if"/"warn_message" in the content block. With that answer a yellow hint appears below the question, the check goes on, and the result lists the question as a warning ("Hinweis"); the proposal can still be created. blocking_answer and warning_answer must be quoted and different, otherwise the check does not load. Several question sets can be combined: questions: [*set_a, *set_b]; a question id may appear only once per check.
Files: app/lib/custom/prerequisite_checks/{question,definition,runner,block_config}.rb, _question.html.erb, prerequisite_checks.js, config/prerequisite_checks.yml (header), locales (result.question_warning, block_config error), specs, prerequisite_checks_howto.md (Bunter Gehweg: permanent_paint warns)

## Admin proposal templates: count subheader
The subheader on admin/proposal_templates used Kaminari's page_entries_info ("Es gibt 3Bürgervorschläge", missing space). Replaced by the own text custom.admin.proposal_templates.index.count ("Es gibt 3 Vorschläge" / "Es gibt 1 Vorschlag"), counting all templates.
Files: app/views/custom/admin/proposal_templates/index.html.erb, config/locales/custom/{de,en}/proposal_templates.yml, spec/requests/custom/admin_proposal_templates_spec.rb

## Prerequisite check: check key from tag is case-insensitive
Tags are looked up case-insensitively, so choosing a check reused an existing tag with other case (e.g. "check:Abpflastern") and the check was "unknown". PrerequisiteChecks.key_for now downcases the key (check keys are always lowercase). Local dev DB: tag "check:Abpflastern" renamed to "check:abpflastern".
Files: app/lib/custom/prerequisite_checks.rb, spec/models/custom/proposal_template_check_spec.rb

## Prerequisite check: same question keys everywhere
config/prerequisite_checks.yml now uses the content block keys: stop_if (was blocking_answer) and warn_if (was warning_answer), with ja/nein or yes/no (quoting no longer needed). Locale texts: questions.<id>.stop_message (was blocked) and .warn_message (was warning). Old or unknown question keys stop the check from loading with an error naming the right key; texts in the YAML file are rejected with a hint to the locale files. Answer normalization shared (PrerequisiteChecks.normalize_answer).
Files: app/lib/custom/prerequisite_checks.rb, app/lib/custom/prerequisite_checks/{definition,block_config}.rb, config/prerequisite_checks.yml, config/locales/custom/{de,en}/prerequisite_checks.yml, specs, prerequisite_checks_howto.md

## Missing and unused translation keys fixed
Admin proposal templates list: delete link and confirmation now use Consul's admin.actions.delete and admin.actions.confirm_delete (with the template title) instead of the non-existent admin.actions.destroy/confirm. Proposals map heading: new key custom.proposals.index.map_of_proposals ("Karte der Vorschläge" / "Map of proposals") instead of the non-existent proposals.index.map_of_proposals. i18n-tasks-use lines for the Abpflastern map settings added. i18n-tasks: no missing, no unused keys.
Files: app/views/custom/admin/proposal_templates/index.html.erb, app/views/custom/proposals/index.html.erb, app/components/custom/proposals/index.html.erb, config/locales/custom/{de,en}/proposals_map.yml, app/components/custom/admin/settings/map_tab_component.rb

## Prerequisite check: field values in messages
Messages in config/prerequisite_checks.yml can show values of the feature at the point, e.g. "Die Steigung beträgt %{slope} %.". The field must be listed under the criterion's "fields:" (fields: [slope]); unlisted placeholders stop the check from loading. Values come from the feature whose message is shown (worst status). Numbers: max. 2 decimals, separators per language (own keys custom.prerequisite_checks.number.separator/delimiter, because Consul's German number format uses "."); true/false -> Ja/Nein; missing -> "–". GeoJSON map data now only contains criterion_id and status per feature (other fields stay on the server).
Files: app/lib/custom/prerequisite_checks/{definition,runner,geojson_store}.rb, config/prerequisite_checks.yml (header), config/locales/custom/{de,en}/prerequisite_checks.yml (number), specs, prerequisite_checks_howto.md (section 4: Showing field values in messages)

## Proposals list: template filter fixed
The scope Proposal.not_templates built its subquery from "templates" inside the scope, which inherited the conditions, order and LIMIT/OFFSET of the query it was chained to: from page 2 of the proposals list on, templates were not excluded. Now the template ids come from the taggings directly (Proposal.template_ids, case-insensitive, hidden templates included).
Files: app/models/custom/proposal.rb, spec/models/custom/proposal_templates_spec.rb

## How-to: field values in the Bunter Gehweg example
prerequisite_checks_howto.md: the Bunter Gehweg example now uses a field value end to end: a steep footpath stretch in constraints.geojson with "slope": "20" and "status": "warn"; footpath criterion with fields: [slope], a warn message showing %{slope} and a pass message as the text for normal footpaths; test points with the expected messages in step 5; section 4 uses the same example. Outdated note about 3 missing i18n keys removed.
