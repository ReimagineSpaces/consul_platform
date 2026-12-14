require "rails_helper"

describe PrerequisiteChecks::Runner do
  let(:definition) { PrerequisiteChecks.find("mikro_wald") }
  let(:public_land) { { "private_property" => "no" } }

  def run(latitude, longitude, answers: public_land)
    PrerequisiteChecks::Runner.new(definition, answers: answers, latitude: latitude,
                                               longitude: longitude).call
  end

  def statuses(result)
    result.criteria.to_h { |criterion| [criterion.id, criterion.status] }
  end

  it "passes outside of all constraint areas" do
    result = run(53.06, 8.83)

    expect(result.status).to eq "pass"
    expect(statuses(result).values).to all(eq "pass")
    expect(result.data_version).to eq "2026-12-01 (Testdaten)"
    expect(result).to be_allows_proposal
  end

  it "fails inside a protected area" do
    result = run(53.095, 8.79)

    expect(result.status).to eq "fail"
    expect(statuses(result)["protected_area"]).to eq "fail"
    expect(result).not_to be_allows_proposal
  end

  it "warns inside a heritage area" do
    result = run(53.076, 8.807)

    expect(result.status).to eq "warn"
    expect(statuses(result)["heritage_site"]).to eq "warn"
    expect(result).to be_allows_proposal
  end

  it "uses the localized message from the data" do
    I18n.with_locale(:de) do
      message = run(53.076, 8.807).criteria.find { |criterion| criterion.id == "heritage_site" }.message

      expect(message).to start_with "Der Ort liegt im Denkmalschutzbereich"
    end
  end

  it "counts points within the tolerance as inside" do
    expect(statuses(run(53.08999, 8.795))["protected_area"]).to eq "fail"
    expect(statuses(run(53.0898, 8.795))["protected_area"]).to eq "pass"
  end

  it "is unknown outside of the covered area" do
    result = run(52.9, 8.5)

    expect(result.status).to eq "unknown"
    expect(result).to be_allows_proposal
  end

  it "fails without querying geodata when the owner did not agree" do
    expect(definition.store).not_to receive(:features_at)

    answers = { "private_property" => "yes", "is_owner" => "no", "owner_consent" => "no" }
    result = run(nil, nil, answers: answers)

    expect(result.status).to eq "fail"
    expect(result.criteria.map(&:id)).to eq ["owner_consent"]
  end

  it "is unavailable when the store fails" do
    allow(definition.store).to receive(:coverage_at).and_raise(PrerequisiteChecks::StoreError, "timeout")

    result = run(53.06, 8.83)

    expect(result.status).to eq "unavailable"
    expect(result).to be_allows_proposal
  end

  it "requires a complete questionnaire" do
    expect { run(53.06, 8.83, answers: {}) }.to raise_error PrerequisiteChecks::Error
  end
end
