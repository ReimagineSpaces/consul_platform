require "rails_helper"

describe "Proposal prerequisite checks" do
  let(:template) do
    create(:proposal, title: "Mikro-Wald", tag_list: "proposal_template, check:mikro_wald, Grün")
  end
  let(:template_without_check) { create(:proposal, title: "Mobiles Grün", tag_list: "proposal_template") }

  describe "template selection" do
    it "links templates with a check to the check page" do
      template
      template_without_check

      get select_template_proposals_path

      expect(response.body).to include proposal_template_check_path(template)
      expect(response.body).to include new_proposal_path(template_id: template_without_check.id).gsub("&",
                                                                                                      "&amp;")
      expect(response.body).not_to include proposal_template_check_path(template_without_check)
    end
  end

  describe "GET check" do
    it "shows the first question" do
      get proposal_template_check_path(template)

      expect(response).to have_http_status :ok
      expect(response.body).to include I18n.t("custom.prerequisite_checks.questions.private_property.text")
      expect(response.body).to include "data-prerequisite-check-map"
      # Consul's stylesheet only shows .map-marker pins inside a .map element
      expect(response.body).to include 'class="map prerequisite-check-map"'
    end

    it "lists the prerequisites in a neutral box between the questions and the map, without actions" do
      get proposal_template_check_path(template)

      body = response.body
      expect(body).to include 'data-result-status="pending"'
      expect(body).to include I18n.t("custom.prerequisite_checks.result.title.pending")
      expect(body).to include I18n.t("custom.prerequisite_checks.criteria.protected_area")
      expect(body).to include 'data-pending-question="owner_consent"'
      expect(body).not_to include "data-check-result"
      expect(body).not_to include I18n.t("custom.prerequisite_checks.result.create_proposal")
      expect(body).not_to include 'class="button hollow"'

      heading = body.index(">#{I18n.t("custom.prerequisite_checks.show.questions_title")}</h2>")
      question = body.index(I18n.t("custom.prerequisite_checks.questions.private_property.text"))
      expect(heading).to be < question
      box = body.index('data-result-status="pending"')
      map = body.index("data-prerequisite-check-map")
      expect(question).to be < box
      expect(box).to be < map
    end

    it "shows the admin's result texts" do
      SiteCustomization::ContentBlock.create!(
        name: "prerequisite_check_mikro_wald", locale: Setting.default_locale.to_s,
        body: "result:\n  pending:\n    title: Was wir prüfen\n  pass:\n    title: Passt"
      )

      get proposal_template_check_path(template)
      expect(response.body).to include "Was wir prüfen"

      post proposal_template_check_path(template),
           params: { answers: { private_property: "no" }, latitude: "53.06", longitude: "8.83" }
      expect(response.body).to include "Passt"
    end

    it "redirects to the proposal form when the template has no check" do
      get proposal_template_check_path(template_without_check)

      expect(response).to redirect_to new_proposal_path(template_id: template_without_check.id)
    end
  end

  describe "configured by admins" do
    before do
      SiteCustomization::ContentBlock.create!(
        name: "prerequisite_check_mikro_wald", locale: Setting.default_locale.to_s,
        body: "intro: Admin intro\nquestions:\n- id: public_space\n  text: Is it public space?\n" \
              "  stop_if: no\n  stop_message: Only public space, sorry."
      )
    end

    it "shows the admin's intro and questions" do
      get proposal_template_check_path(template)

      expect(response.body).to include "Admin intro"
      expect(response.body).to include "Is it public space?"
      default_question = I18n.t("custom.prerequisite_checks.questions.private_property.text")
      expect(response.body).not_to include default_question
    end

    it "stops with the admin's message" do
      post proposal_template_check_path(template), params: { answers: { public_space: "no" }}

      expect(response.body).to include 'data-result-status="fail"'
      expect(response.body).to include "Only public space, sorry."
    end

    it "shows a warning without stopping the check" do
      SiteCustomization::ContentBlock.last.update!(
        body: "questions:\n- id: carpark\n  text: Is there a car park below?\n" \
              "  warn_if: yes\n  warn_message: Contact the water authority first."
      )

      get proposal_template_check_path(template)

      expect(response.body).to include 'data-warning-answer="yes"'
      expect(page_warning_hidden?).to be true

      post proposal_template_check_path(template),
           params: { answers: { carpark: "yes" }, latitude: "53.06", longitude: "8.83" }

      expect(response.body).to include 'data-result-status="warn"'
      expect(page_warning_hidden?).to be false
      expect(response.body.scan("Contact the water authority first.").size).to eq 2
      expect(response.body).to include I18n.t("custom.prerequisite_checks.result.create_proposal")
    end

    def page_warning_hidden?
      Nokogiri::HTML(response.body).at_css("[data-warning-message]").key?("hidden")
    end

    it "runs the geodata check when the admin's questions are answered" do
      post proposal_template_check_path(template),
           params: { answers: { public_space: "yes" }, latitude: "53.06", longitude: "8.83" }

      expect(response.body).to include 'data-result-status="pass"'
    end
  end

  describe "POST check" do
    it "shows a passing result with a link to create the proposal" do
      post proposal_template_check_path(template),
           params: { answers: { private_property: "no" }, latitude: "53.06", longitude: "8.83", zoom: "15" }

      expect(response).to have_http_status :ok
      expect(response.body).to include 'data-result-status="pass"'
      expect(response.body).to include "check_token="
      expect(response.body).to include I18n.t("custom.prerequisite_checks.result.choose_other")

      result = response.body.index("data-check-result")
      expect(response.body.index("data-prerequisite-check-map")).to be > result
      pending_box = response.body[/<section[^>]*data-check-pending[^>]*>/]
      expect(pending_box).to include "hidden"
    end

    it "shows a failing result without a link to create the proposal" do
      post proposal_template_check_path(template),
           params: { answers: { private_property: "no" }, latitude: "53.095", longitude: "8.79" }

      expect(response.body).to include 'data-result-status="fail"'
      expect(response.body).not_to include "check_token="
    end

    it "fails without the owner's consent and needs no location" do
      post proposal_template_check_path(template),
           params: { answers: { private_property: "yes", is_owner: "no", owner_consent: "no" }}

      expect(response.body).to include 'data-result-status="fail"'
      blocked_message = I18n.t("custom.prerequisite_checks.questions.owner_consent.stop_message")
      expect(response.body).to include CGI.escapeHTML(blocked_message)
    end

    it "asks for missing answers and the location" do
      post proposal_template_check_path(template), params: { answers: { private_property: "no" }}

      expect(response).to have_http_status :unprocessable_entity
      expect(response.body).to include I18n.t("custom.prerequisite_checks.show.incomplete")
    end
  end

  describe "new proposal from a template with a check" do
    before { sign_in(create(:user, :level_two)) }

    it "redirects to the check without a valid token" do
      get new_proposal_path(template_id: template.id, check_token: "forged")

      expect(response).to redirect_to proposal_template_check_path(template)
    end

    it "prefills the location from the token" do
      Setting["feature.map"] = true
      token = PrerequisiteChecks.generate_token(template, latitude: 53.06, longitude: 8.83, zoom: 15)

      get new_proposal_path(template_id: template.id, check_token: token)

      expect(response).to have_http_status :ok
      expect(response.body).to include 'value="53.06"'
      expect(response.body).to include 'value="8.83"'
      expect(response.body).to include "Mikro-Wald"
      expect(response.body).not_to include "check:mikro_wald"
    end

    it "does not accept a token for another template" do
      token = PrerequisiteChecks.generate_token(template_without_check)

      get new_proposal_path(template_id: template.id, check_token: token)

      expect(response).to redirect_to proposal_template_check_path(template)
    end
  end
end
