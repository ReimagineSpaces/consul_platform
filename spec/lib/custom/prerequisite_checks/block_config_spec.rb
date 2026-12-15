require "rails_helper"

describe PrerequisiteChecks::BlockConfig do
  let(:definition) { PrerequisiteChecks.find("mikro_wald") }
  let(:flow) do
    <<~YAML
      intro: "Hallo"
      questions:
        - id: public_space
          text: "Ist es eine öffentliche Fläche?"
          stop_if: nein
          stop_message: "Nur öffentliche Flächen."
        - id: shade
          text: "Gibt es Schatten?"
          show_if: { public_space: ja }
      criteria:
        protected_area: "Wasserschutz"
    YAML
  end

  def config(body, structure: true)
    PrerequisiteChecks::BlockConfig.new(body, definition: definition, structure: structure)
  end

  it "reads the question flow, normalizing ja/nein and yes/no" do
    result = config(flow)

    expect(result).to be_valid
    expect(result.questions).to eq [
      { "id" => "public_space", "show_if" => {}, "blocking_answer" => "no", "warning_answer" => nil },
      { "id" => "shade",
        "show_if" => { "public_space" => "yes" },
        "blocking_answer" => nil,
        "warning_answer" => nil }
    ]
    expect(result.intro).to eq "Hallo"
    expect(result.question_text("shade")).to eq "Gibt es Schatten?"
    expect(result.stop_message("public_space")).to eq "Nur öffentliche Flächen."
    expect(result.criterion_label("protected_area")).to eq "Wasserschutz"
  end

  it "accepts YAML booleans as answers" do
    body = "questions:\n- id: a\n  text: A\n" \
           "- id: b\n  text: B\n  show_if: { a: yes }\n  stop_if: no\n  stop_message: Stop"

    expect(config(body).questions.last).to include("show_if" => { "a" => "yes" }, "blocking_answer" => "no")
  end

  it "accepts an empty block" do
    expect(config("")).to be_valid
    expect(config("").questions).to be nil
  end

  it "reports YAML syntax errors with the line" do
    result = config("questions:\n  - id: a\n text: wrong indentation")

    expect(result).not_to be_valid
    expect(result.errors.first).to match(/The text is not valid YAML \(line \d+: did not find expected key\)/)
  end

  it "reports structural mistakes" do
    body = <<~YAML
      foo: 1
      questions:
        - id: a
          text: A
        - id: a
          text: ""
          show_if: { later: ja }
          stop_if: maybe
          colour: red
        - "just text"
      criteria:
        unknown_criterion: "X"
    YAML

    errors = config(body).errors.join("\n")

    expect(errors).to include 'Unknown entry "foo"'
    expect(errors).to include 'the id "a" is used more than once'
    expect(errors).to include "Question 2 (a): text: please enter a text"
    expect(errors).to include '"show_if" refers to "later", which is not an earlier question'
    expect(errors).to include '"maybe" is not a valid answer'
    expect(errors).to include "stop_message: please enter a text"
    expect(errors).to include 'unknown entry "colour"'
    expect(errors).to include "Question 3: every question needs"
    expect(errors).to include 'Unknown criterion "unknown_criterion"'
  end

  it "does not allow an empty question list in the flow" do
    expect(config("questions: []").errors.join).to include "must not be empty"
  end

  describe "warnings" do
    it "reads warn_if and warn_message" do
      body = "questions:\n- id: carpark\n  text: Tiefgarage?\n" \
             "  warn_if: ja\n  warn_message: Wasserbehörde fragen"

      result = config(body)

      expect(result).to be_valid
      expect(result.questions.first).to include("warning_answer" => "yes", "blocking_answer" => nil)
      expect(result.warn_message("carpark")).to eq "Wasserbehörde fragen"
    end

    it "requires a valid answer, a message and an answer different from stop_if" do
      body = "questions:\n- id: a\n  text: A\n  warn_if: vielleicht\n" \
             "- id: b\n  text: B\n  warn_if: ja\n" \
             "- id: c\n  text: C\n  warn_if: ja\n  warn_message: W\n  stop_if: ja\n  stop_message: S"

      errors = config(body).errors.join("\n")

      expect(errors).to include "warn_if"
      expect(errors).to include "warn_message"
      expect(errors).to match(/stop_if.*warn_if/)
    end
  end

  describe "result texts" do
    it "reads titles and summaries per status" do
      result = config("result:\n  pending:\n    title: Wird geprüft\n  pass:\n    summary: Alles gut")

      expect(result).to be_valid
      expect(result.result_text("pending", :title)).to eq "Wird geprüft"
      expect(result.result_text("pass", :summary)).to eq "Alles gut"
      expect(result.result_text("pass", :title)).to be nil
    end

    it "reports unknown statuses and entries" do
      errors = config("result:\n  great:\n    title: X\n  pass:\n    text: X\n  fail: X").errors.join("\n")

      expect(errors).to include 'Unknown status "great"'
      expect(errors).to include 'Unknown entry "text" under "result: pass"'
      expect(errors).to include '"result: fail" must contain "title" and/or "summary"'
    end
  end

  it "accepts labels for questions in the criteria" do
    expect(config("criteria:\n  owner_consent: Zustimmung")).to be_valid
    expect(config(flow + "  public_space: Öffentlich\n")).to be_valid
  end

  describe "translation blocks" do
    it "ignores the flow and only accepts existing question ids" do
      result = config("questions:\n- id: is_owner\n  text: Own it?\n  show_if: { nothing: maybe }",
                      structure: false)

      expect(result).to be_valid
      expect(result.questions).to be nil
      expect(result.question_text("is_owner")).to eq "Own it?"
    end

    it "rejects questions that are not in the flow" do
      result = config("questions:\n- id: new_question\n  text: New?", structure: false)

      expect(result.errors.join).to include 'there is no question "new_question" in the flow'
    end
  end

  describe ".dump" do
    it "produces a valid block with the current configuration" do
      dumped = PrerequisiteChecks::BlockConfig.dump(definition)
      result = config(dumped)

      expect(result).to be_valid
      expect(result.questions.map do |question|
        question["id"]
      end).to eq %w[private_property is_owner owner_consent]
      expect(result.questions.last["blocking_answer"]).to eq "no"
      expect(result.question_text("is_owner")).to eq "Are you the owner?"
      expect(result.questions_title).to eq "Questions about your proposal"
      expect(result.criterion_label("owner_consent")).to eq "Owner's consent"
      expect(result.result_text("pass", :title)).to eq "Prerequisites met"
      expect(result.result_text("pending", :summary)).to include "we check for your proposal"
    end
  end
end
