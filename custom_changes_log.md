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
