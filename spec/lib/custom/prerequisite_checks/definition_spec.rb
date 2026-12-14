require "rails_helper"

describe PrerequisiteChecks::Definition do
  let(:block_name) { "prerequisite_check_mikro_wald" }
  let(:default_locale) { Setting.default_locale.to_s }
  let(:other_locale) { (Setting.enabled_locales.map(&:to_s) - [default_locale]).first }

  def definition
    PrerequisiteChecks.find("mikro_wald")
  end

  it "uses the questions and texts from the YAML and locale files without blocks" do
    expect(definition.question_ids).to eq %w[private_property is_owner owner_consent]
    expect(definition.questions.second.text).to eq "Are you the owner?"
    expect(definition.intro).to eq I18n.t("custom.prerequisite_checks.show.intro")
  end

  context "with a block in the default language" do
    before do
      SiteCustomization::ContentBlock.create!(name: block_name, locale: default_locale, body: <<~YAML)
        intro: "Custom intro"
        questions:
          - id: public_space
            text: "Is it public space?"
            stop_if: no
            stop_message: "Only public space."
        criteria:
          protected_area: "Water protection"
      YAML
    end

    it "takes the question flow and texts from the block" do
      I18n.with_locale(default_locale) do
        expect(definition.question_ids).to eq ["public_space"]
        expect(definition.questions.first.blocking_answer).to eq "no"
        expect(definition.questions.first.text).to eq "Is it public space?"
        expect(definition.questions.first.blocked_message).to eq "Only public space."
        expect(definition.intro).to eq "Custom intro"
        expect(definition.criterion_label("protected_area")).to eq "Water protection"
        heritage_label = I18n.t("custom.prerequisite_checks.criteria.heritage_site")
        expect(definition.criterion_label("heritage_site")).to eq heritage_label
      end
    end

    it "takes translated texts from the other language's block and falls back to the default block" do
      SiteCustomization::ContentBlock.create!(name: block_name, locale: other_locale,
                                              body: "questions:\n- id: public_space\n  text: Translated?")

      I18n.with_locale(other_locale) do
        expect(definition.questions.first.text).to eq "Translated?"
        expect(definition.intro).to eq "Custom intro"
      end
    end

    it "uses the check page questions from the block" do
      state = definition.questionnaire.evaluate("public_space" => "no")

      expect(state).to be_blocked
    end
  end

  it "ignores a block that became invalid and falls back to the YAML" do
    block = SiteCustomization::ContentBlock.create!(name: block_name, locale: default_locale,
                                                    body: "criteria:\n  protected_area: X")
    block.update_column(:body, "criteria:\n  removed_criterion: X")

    expect(definition.question_ids).to eq %w[private_property is_owner owner_consent]
    protected_area_label = I18n.t("custom.prerequisite_checks.criteria.protected_area")
    expect(definition.criterion_label("protected_area")).to eq protected_area_label
  end

  describe "#store" do
    it "uses the YAML geodata without layer settings" do
      expect(definition.store).to be_a PrerequisiteChecks::GeojsonStore
    end

    it "uses ArcGIS when the layer setting is filled in" do
      Setting["prerequisite_checks.mikro_wald.constraints_url"] = "https://example.org/FeatureServer/0"
      Setting["prerequisite_checks.mikro_wald.coverage_url"] = "https://example.org/FeatureServer/1"

      store = definition.store

      expect(store).to be_a PrerequisiteChecks::ArcgisStore
      expect(store.constraints_url).to eq "https://example.org/FeatureServer/0"
      expect(store.coverage_url).to eq "https://example.org/FeatureServer/1"
    end
  end
end
