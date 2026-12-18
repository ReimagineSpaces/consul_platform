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

  it "lists the owner's consent as met when it was given" do
    answers = { "private_property" => "yes", "is_owner" => "no", "owner_consent" => "yes" }

    result = run(53.06, 8.83, answers: answers)

    expect(result.criteria.map(&:id)).to eq %w[owner_consent protected_area heritage_site utility_lines]
    expect(statuses(result)["owner_consent"]).to eq "pass"
    expect(statuses(run(53.06, 8.83))).not_to have_key "owner_consent"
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

  def message(result, id)
    result.criteria.find { |criterion| criterion.id == id }.message
  end

  it "takes the message for the feature's status from the check config, in the user's language" do
    id = "heritage_site"

    I18n.with_locale(:de) do
      expect(message(run(53.076, 8.807), id)).to start_with "Der Ort liegt in einem Denkmalschutzbereich"
    end
    expect(message(run(53.076, 8.807), id)).to start_with "The location is inside a heritage area"
  end

  it "takes the message for the feature's message_key" do
    water_protection = "The location is inside a water protection area"

    expect(message(run(53.095, 8.79), "protected_area")).to start_with water_protection
  end

  describe "criteria with rule: require" do
    # A street from lat 53.0780 to 53.0800: footpaths along both edges, a
    # narrow part of the north footpath and a steep part of the south
    # footpath marked "warn".
    let(:footpaths) do
      square = ->(south, north, west = 8.80, east = 8.81) do
        [[[west, south], [east, south], [east, north], [west, north], [west, south]]]
      end
      {
        type: "FeatureCollection",
        features: [
          { type: "Feature",
            properties: { criterion_id: "footpath" },
            geometry: { type: "Polygon", coordinates: square.call(53.0780, 53.0781) }},
          { type: "Feature",
            properties: { criterion_id: "footpath", status: "pass" },
            geometry: { type: "Polygon", coordinates: square.call(53.0799, 53.0800) }},
          { type: "Feature",
            properties: { criterion_id: "footpath", status: "warn", message_key: "narrow" },
            geometry: { type: "Polygon", coordinates: square.call(53.0799, 53.0800, 8.809, 8.81) }},
          { type: "Feature",
            properties: { criterion_id: "footpath", status: "warn", slope: 8.25 },
            geometry: { type: "Polygon", coordinates: square.call(53.0780, 53.0781, 8.809, 8.81) }}
        ]
      }
    end
    let(:dir) { Dir.mktmpdir }
    let(:definition) do
      File.write(File.join(dir, "footpaths.geojson"), footpaths.to_json)
      PrerequisiteChecks::Definition.new("bunter_gehweg", {
        "criteria" => {
          "footpath" => {
            "rule" => "require",
            "fields" => ["slope"],
            "messages" => { "outside" => { "en" => "Not on a footpath." },
                            "narrow" => { "en" => "The footpath is narrow here." },
                            "warn" => { "de" => "Die Steigung beträgt %{slope} %.",
                                        "en" => "The slope is %{slope} %." }}
          }
        },
        "store" => { "type" => "geojson", "constraints" => File.join(dir, "footpaths.geojson") }
      })
    end

    after { FileUtils.remove_entry(dir) }

    it "passes on a footpath, with or without status" do
      expect(statuses(run(53.07805, 8.805, answers: {}))).to eq("footpath" => "pass")
      expect(statuses(run(53.07995, 8.805, answers: {}))).to eq("footpath" => "pass")
    end

    it "fails outside all footpaths with the outside message" do
      result = run(53.0790, 8.805, answers: {})

      expect(result.status).to eq "fail"
      expect(message(result, "footpath")).to eq "Not on a footpath."
    end

    it "uses the worst status of overlapping areas" do
      result = run(53.07995, 8.8095, answers: {})

      expect(result.status).to eq "warn"
      expect(message(result, "footpath")).to eq "The footpath is narrow here."
    end

    it "marks the required criteria for the map" do
      expect(definition.map_layers[:required_criteria]).to eq ["footpath"]
    end

    it "shows the feature's field values in the message, formatted for the language" do
      expect(message(run(53.07805, 8.8095, answers: {}), "footpath")).to eq "The slope is 8.25 %."

      I18n.with_locale(:de) do
        expect(message(run(53.07805, 8.8095, answers: {}), "footpath")).to eq "Die Steigung beträgt 8,25 %."
      end
    end

    it "keeps field values off the map data embedded in the page" do
      properties = definition.map_layers[:constraints]["features"].map { |feature| feature["properties"] }

      expect(properties.last).to eq("criterion_id" => "footpath", "status" => "warn")
      expect(properties.flat_map(&:keys).uniq).to match_array %w[criterion_id status]
    end
  end

  it "counts points within the tolerance as inside" do
    allow(definition).to receive(:tolerance_m).and_return(2.0) # the point is ~1.1 m away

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

  describe "questions with warn_if" do
    let(:definition) do
      PrerequisiteChecks::Definition.new("example", {
        "questions" => [
          { "id" => "carpark", "warn_if" => "yes" },
          { "id" => "consent", "stop_if" => "no" }
        ]
      })
    end

    before do
      allow(I18n).to receive(:t).and_call_original
      allow(I18n).to receive(:t).with("custom.prerequisite_checks.questions.carpark.warn_message", any_args)
                                .and_return("Contact the water authority.")
    end

    it "lists the question as a warning and goes on" do
      result = run(nil, nil, answers: { "carpark" => "yes", "consent" => "yes" })

      expect(result.criteria.map(&:id)).to eq %w[carpark consent]
      expect(statuses(result)).to eq("carpark" => "warn", "consent" => "pass")
      expect(result.criteria.first.message).to eq "Contact the water authority."
      expect(result.status).to eq "warn"
      expect(result).to be_allows_proposal
    end

    it "does not mention the question for the other answer" do
      result = run(nil, nil, answers: { "carpark" => "no", "consent" => "yes" })

      expect(statuses(result)).to eq("consent" => "pass")
    end

    it "keeps the warning when a later question stops the check" do
      result = run(nil, nil, answers: { "carpark" => "yes", "consent" => "no" })

      expect(statuses(result)).to eq("carpark" => "warn", "consent" => "fail")
      expect(result.status).to eq "fail"
    end
  end

  it "requires a complete questionnaire" do
    expect { run(53.06, 8.83, answers: {}) }.to raise_error PrerequisiteChecks::Error
  end
end
