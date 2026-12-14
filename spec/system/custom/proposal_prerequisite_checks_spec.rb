require "rails_helper"

describe "Proposal prerequisite checks" do
  let!(:template) do
    create(:proposal, title: "Mikro-Wald", tag_list: "proposal_template, check:mikro_wald")
  end

  before do
    Setting["feature.map"] = true
    Setting["map.latitude"] = 53.06
    Setting["map.longitude"] = 8.83
    Setting["map.zoom"] = 14
  end

  scenario "Question path on private property", :js do
    visit select_template_proposals_path
    expect(page).to have_content "we first check whether the prerequisites are met"
    click_link "Create proposal"

    expect(page).to have_content "Will the proposal be carried out on private property?"
    expect(page).not_to have_content "Are you the owner?"
    expect(page).not_to have_content "Mark the location on the map"

    within_fieldset("Will the proposal be carried out on private property?") { choose "Yes" }
    expect(page).to have_content "Are you the owner?"
    expect(page).not_to have_content "Has the owner agreed"

    within_fieldset("Are you the owner?") { choose "No" }
    within_fieldset("Has the owner agreed to the proposal being published here?") { choose "No" }

    expect(page).to have_content "Without the owner's consent the proposal cannot be published here."
    expect(page).not_to have_content "Mark the location on the map"

    within_fieldset("Has the owner agreed to the proposal being published here?") { choose "Yes" }
    expect(page).not_to have_content "Without the owner's consent"
    expect(page).to have_content "Mark the location on the map"

    within_fieldset("Are you the owner?") { choose "Yes" }
    expect(page).not_to have_content "Has the owner agreed"
    expect(page).to have_content "Mark the location on the map"
  end

  scenario "Mark the location and create a proposal", :js do
    login_as(create(:user, :level_two))
    visit proposal_template_check_path(template)

    within_fieldset("Will the proposal be carried out on private property?") { choose "No" }

    expect(page).to have_button "Check prerequisites", disabled: true

    find(".prerequisite-check-map").click

    expect(page).to have_css ".map-icon"
    click_button "Check prerequisites"

    expect(page).to have_content "Prerequisites met"
    expect(page).to have_content "Data as of 2026-12-01 (Testdaten)."

    click_link "Create proposal for this location"

    expect(page).to have_field "Proposal title", with: "Mikro-Wald"
    expect(find("#proposal_map_location_attributes_latitude",
                visible: :hidden).value.to_f).to be_within(0.01).of(53.06)
  end
end
