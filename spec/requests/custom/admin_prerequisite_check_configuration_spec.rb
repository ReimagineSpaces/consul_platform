require "rails_helper"

describe "Admin configuration of prerequisite checks" do
  before { sign_in(create(:administrator).user) }

  let(:default_locale) { Setting.default_locale.to_s }

  describe "content blocks" do
    it "offers a block for each check" do
      get new_admin_site_customization_content_block_path

      expect(response.body).to include 'value="prerequisite_check_mikro_wald"'
      expect(response.body).to include "Prerequisite check: micro forest"
    end

    it "saves a valid block" do
      post admin_site_customization_content_blocks_path, params: {
        site_customization_content_block: {
          name: "prerequisite_check_mikro_wald",
          locale: default_locale,
          body: "questions:\n- id: public_space\n  text: Public?"
        }
      }

      expect(response).to redirect_to admin_site_customization_content_blocks_path
      expect(PrerequisiteChecks.find("mikro_wald").question_ids).to eq ["public_space"]
    end

    it "shows what is wrong with an invalid block" do
      post admin_site_customization_content_blocks_path, params: {
        site_customization_content_block: {
          name: "prerequisite_check_mikro_wald",
          locale: default_locale,
          body: "questions:\n- id: a\n  text: A\n  show_if: { b: yes }"
        }
      }

      expect(response).to have_http_status :ok
      message = '"show_if" refers to "b", which is not an earlier question'
      expect(response.body).to include CGI.escapeHTML(message)
      expect(SiteCustomization::ContentBlock.count).to eq 0
    end

    it "still validates the other blocks as before" do
      block = SiteCustomization::ContentBlock.new(name: "footer", locale: default_locale,
                                                  body: "<li>not YAML: [</li>")

      expect(block).to be_valid
    end
  end

  describe "layer settings" do
    before do
      Setting["feature.map"] = true
      Setting["prerequisite_checks.mikro_wald.constraints_url"] = nil
      Setting["prerequisite_checks.mikro_wald.coverage_url"] = nil
    end

    it "shows the layer URLs on the map tab" do
      get admin_settings_path

      expect(response.body).to include "Prerequisite check micro forest: ArcGIS layer with restrictions"
      expect(response.body).to include "Prerequisite check micro forest: ArcGIS layer with checked area"
    end
  end

  describe "template form" do
    it "shows how to configure the selected check, with the current configuration" do
      template = create(:proposal, tag_list: "proposal_template, check:mikro_wald")

      get edit_admin_proposal_template_path(template)

      expect(response.body).to include "Adjust questions, texts and geodata"
      expect(response.body).to include "- id: owner_consent"
      expect(response.body).to include admin_site_customization_content_blocks_path
    end
  end
end
