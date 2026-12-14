require "rails_helper"

describe PrerequisiteChecks::Questionnaire do
  let(:questionnaire) { PrerequisiteChecks.find("mikro_wald").questionnaire }

  def visible_ids(answers)
    questionnaire.evaluate(answers).visible.map(&:id)
  end

  it "only shows the first question at the beginning" do
    state = questionnaire.evaluate({})

    expect(state.visible.map(&:id)).to eq ["private_property"]
    expect(state).not_to be_complete
  end

  it "is complete when the property is not private" do
    state = questionnaire.evaluate("private_property" => "no")

    expect(state).to be_complete
    expect(state.visible.map(&:id)).to eq ["private_property"]
  end

  it "asks for the owner when the property is private" do
    expect(visible_ids("private_property" => "yes")).to eq %w[private_property is_owner]
  end

  it "does not ask for consent when the user is the owner" do
    state = questionnaire.evaluate("private_property" => "yes", "is_owner" => "yes", "owner_consent" => "no")

    expect(state).to be_complete
    expect(state).not_to be_blocked
    expect(state.answers).to eq("private_property" => "yes", "is_owner" => "yes")
  end

  it "asks for consent when the user is not the owner" do
    expect(visible_ids("private_property" => "yes",
                       "is_owner" => "no")).to eq %w[private_property is_owner
                                                     owner_consent]
  end

  it "is blocked without the owner's consent" do
    state = questionnaire.evaluate("private_property" => "yes", "is_owner" => "no", "owner_consent" => "no")

    expect(state).to be_blocked
    expect(state.blocking_question.id).to eq "owner_consent"
  end

  it "is complete with the owner's consent" do
    state = questionnaire.evaluate("private_property" => "yes", "is_owner" => "no", "owner_consent" => "yes")

    expect(state).to be_complete
  end

  it "ignores answers that are not valid options" do
    expect(questionnaire.evaluate("private_property" => "maybe")).not_to be_complete
  end
end
