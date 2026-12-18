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

  describe "result texts" do
    it "falls back to the locale files" do
      expect(definition.result_title("pass")).to eq "Prerequisites met"
      pending_summary = I18n.t("custom.prerequisite_checks.result.summary.pending")
      expect(definition.result_summary("pending")).to eq pending_summary
    end

    it "takes texts from the block" do
      SiteCustomization::ContentBlock.create!(name: block_name, locale: default_locale,
                                              body: "result:\n  pass:\n    title: Super")

      expect(definition.result_title("pass")).to eq "Super"
      expect(definition.result_summary("pass")).to eq I18n.t("custom.prerequisite_checks.result.summary.pass")
    end
  end

  it "lists the stopping questions and the geodata criteria before the check" do
    criteria = definition.pending_criteria

    expect(criteria.map(&:id)).to eq %w[owner_consent protected_area heritage_site utility_lines]
    expect(criteria.map(&:status).uniq).to eq ["pending"]
    expect(criteria.first.label).to eq "Owner's consent"
  end

  describe "#criterion_message" do
    let(:check) do
      PrerequisiteChecks::Definition.new("example", {
        "criteria" => {
          "footpath" => { "rule" => "exclude",
                          "messages" => { "fail" => { "de" => "Kein Gehweg", "en" => "No footpath" },
                                          "building" => { "de" => "Gebäude" }}},
          "trees" => { "rule" => "exclude" }
        }
      })
    end

    it "looks up the message by message_key, then by status, in the user's language" do
      expect(check.criteria).to eq %w[footpath trees]
      expect(check.criterion_message("footpath", "fail")).to eq "No footpath"
      expect(check.criterion_message("footpath", "fail", "unknown_key")).to eq "No footpath"
      expect(check.criterion_message("footpath", "warn")).to be nil
      expect(check.criterion_message("trees", "fail")).to be nil
      I18n.with_locale(:de) { expect(check.criterion_message("footpath", "fail")).to eq "Kein Gehweg" }
    end

    it "falls back to another language" do
      expect(check.criterion_message("footpath", "fail", "building")).to eq "Gebäude"
    end
  end

  describe "criterion rules" do
    def build(criteria)
      PrerequisiteChecks::Definition.new("example", { "criteria" => criteria })
    end

    it "requires a known rule for every criterion" do
      error = PrerequisiteChecks::Error

      expect { build("footpath" => { "rule" => "inside" }) }.to raise_error error, /unknown rule "inside"/
      expect { build("footpath" => { "messages" => {}}) }.to raise_error error, /missing/
      expect { build(["footpath"]) }.to raise_error error, /must be a map/
    end

    it "knows which criteria are allowed areas" do
      check = build("a" => { "rule" => "exclude" }, "b" => { "rule" => "require" })

      expect(check.required_criteria).to eq ["b"]
    end
  end

  describe "questions in the YAML file" do
    def build(question)
      PrerequisiteChecks::Definition.new("example", "questions" => [question])
    end

    it "uses the same keys and answers as content blocks" do
      check = build("id" => "a", "show_if" => { "b" => "ja" }, "stop_if" => false, "warn_if" => "yes")

      question = check.questions.first
      expect(question.show_if).to eq("b" => "yes")
      expect(question.blocking_answer).to eq "no"
      expect(question.warning_answer).to eq "yes"
    end

    it "names the new key for the old names and rejects unknown keys" do
      error = PrerequisiteChecks::Error

      expect { build("id" => "a", "blocking_answer" => "no") }.to raise_error error, /renamed to stop_if/
      expect { build("id" => "a", "warning_answer" => "no") }.to raise_error error, /renamed to warn_if/
      expect { build("id" => "a", "stop_message" => "x") }.to raise_error error, /locale files/
      expect { build("id" => "a", "stop" => "no") }.to raise_error error, /allowed: id, show_if/
    end

    it "rejects invalid and equal answers" do
      error = PrerequisiteChecks::Error

      expect { build("id" => "a", "warn_if" => "maybe") }.to raise_error error, /not ja\/nein/
      expect { build("id" => "a", "show_if" => { "b" => "x" }) }.to raise_error error, /show_if b/
      expect { build("id" => "a", "warn_if" => "ja", "stop_if" => "yes") }
        .to raise_error error, /must be different/
      expect { build("id" => "a", "warn_if" => "ja", "stop_if" => "nein") }.not_to raise_error
    end
  end

  describe "field values in messages" do
    def build(options)
      criteria = { "footpath" => { "rule" => "require" }.merge(options) }
      PrerequisiteChecks::Definition.new("example", "criteria" => criteria)
    end

    it "fills in listed fields and shows a dash for missing values" do
      check = build("fields" => ["slope", "name"],
                    "messages" => { "warn" => { "en" => "%{name}: slope %{slope} %" }})

      expect(check.criterion_fields("footpath")).to eq %w[slope name]
      expect(check.criterion_message("footpath", "warn", nil, { "slope" => 12, "name" => "Weg 1" }))
        .to eq "Weg 1: slope 12 %"
      expect(check.criterion_message("footpath", "warn", nil, { "slope" => 0.5 })).to eq "–: slope 0.5 %"
      expect(check.criterion_message("footpath", "warn")).to eq "–: slope – %"
    end

    it "rejects placeholders for fields that are not listed and invalid field lists" do
      error = PrerequisiteChecks::Error

      expect { build("messages" => { "warn" => { "de" => "%{slope} %" }}) }
        .to raise_error error, /message warn de uses %\{slope\}, which is not listed under fields \(none\)/
      expect { build("fields" => ["width"], "messages" => { "warn" => "%{slope}" }) }
        .to raise_error error, /%\{slope\}.*\(width\)/
      expect { build("fields" => "slope") }.to raise_error error, /fields must be a list/
      expect { build("fields" => ["slope gradient"]) }.to raise_error error, /fields must be a list/
    end
  end

  describe "combined question sets" do
    it "joins several sets in order" do
      config = YAML.safe_load(<<~YAML, aliases: true)
        question_sets:
          a: &a
            - id: first
          b: &b
            - id: second
              stop_if: "no"
        check:
          questions: [*a, *b]
      YAML

      check = PrerequisiteChecks::Definition.new("example", config["check"])

      expect(check.yaml_question_ids).to eq %w[first second]
    end

    it "rejects a question id used twice" do
      config = { "questions" => [[{ "id" => "first" }], [{ "id" => "first" }]] }

      expect { PrerequisiteChecks::Definition.new("example", config) }
        .to raise_error PrerequisiteChecks::Error, /used more than once: first/
    end
  end

  it "loads every check in config/prerequisite_checks.yml" do
    PrerequisiteChecks.keys.each { |key| expect(PrerequisiteChecks.find(key).criteria).to be_present }
  end

  it "has German and English texts for every message in config/prerequisite_checks.yml" do
    PrerequisiteChecks.keys.each do |key|
      config = PrerequisiteChecks.configs.fetch(key)
      next unless config["criteria"].is_a?(Hash)

      config["criteria"].each do |id, options|
        (options || {}).fetch("messages", {}).each do |message_key, texts|
          expect(texts.keys).to match_array(%w[de en]), "#{key}.#{id}.messages.#{message_key}"
        end
      end
    end
  end

  it "has German and English texts for every stop_if and warn_if in config/prerequisite_checks.yml" do
    PrerequisiteChecks.keys.each do |key|
      Array(PrerequisiteChecks.configs.fetch(key)["questions"]).flatten.each do |question|
        { "stop_if" => "stop_message", "warn_if" => "warn_message" }.each do |answer_key, text|
          next unless question.key?(answer_key)

          %i[de en].each do |locale|
            text_key = "custom.prerequisite_checks.questions.#{question["id"]}.#{text}"
            expect(I18n.exists?(text_key, locale)).to be(true), "#{key}: #{text_key} (#{locale})"
          end
        end
      end
    end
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
