require "rails_helper"

describe PrerequisiteChecks::ArcgisStore do
  let(:stubs) { Faraday::Adapter::Test::Stubs.new }
  let(:connection) { Faraday.new { |faraday| faraday.adapter :test, stubs } }
  let(:base) { "https://example.org/arcgis/rest/services/checks/FeatureServer" }
  let(:store) do
    PrerequisiteChecks::ArcgisStore.new(
      { "constraints_url" => "#{base}/0", "coverage_url" => "#{base}/1/" },
      connection: connection
    )
  end

  def json(body)
    [200, { "Content-Type" => "application/json" }, body.to_json]
  end

  it "queries the constraints layer with a WGS84 point and tolerance" do
    stubs.get("#{base}/0/query") do |env|
      params = env.params
      geometry = JSON.parse(params["geometry"])

      expect(geometry).to eq("x" => 8.8, "y" => 53.1, "spatialReference" => { "wkid" => 4326 })
      expect(params).to include("geometryType" => "esriGeometryPoint", "inSR" => "4326",
                                "spatialRel" => "esriSpatialRelIntersects", "distance" => "2.0",
                                "units" => "esriSRUnit_Meter", "returnGeometry" => "false", "f" => "json")

      json(features: [{ attributes: { criterion_id: "protected_area", status: "fail" }}])
    end

    features = store.features_at(53.1, 8.8, tolerance_m: 2.0)

    expect(features).to eq [{ "criterion_id" => "protected_area", "status" => "fail" }]
  end

  it "returns the coverage attributes or nil" do
    stubs.get("#{base}/1/query") { json(features: [{ attributes: { data_version: "2026-12-01" }}]) }
    expect(store.coverage_at(53.1, 8.8)).to eq("data_version" => "2026-12-01")

    stubs.get("#{base}/1/query") { json(features: []) }
    other_store = PrerequisiteChecks::ArcgisStore.new(
      { "constraints_url" => "#{base}/0", "coverage_url" => "#{base}/1" },
      connection: Faraday.new do |faraday|
        faraday.adapter :test, Faraday::Adapter::Test::Stubs.new { |s|
          s.get("#{base}/1/query") { json(features: []) }
        }
      end
    )
    expect(other_store.coverage_at(53.1, 8.8)).to be nil
  end

  it "raises a store error for ArcGIS errors reported with HTTP 200" do
    stubs.get("#{base}/0/query") { json(error: { code: 498, message: "Invalid token." }) }

    expect { store.features_at(53.1, 8.8) }.to raise_error(PrerequisiteChecks::StoreError, /Invalid token/)
  end

  it "raises a store error for HTTP errors" do
    stubs.get("#{base}/0/query") { [500, {}, "oops"] }

    expect { store.features_at(53.1, 8.8) }.to raise_error(PrerequisiteChecks::StoreError, /HTTP 500/)
  end

  it "raises a store error for timeouts" do
    stubs.get("#{base}/0/query") { raise Faraday::TimeoutError }

    expect { store.features_at(53.1, 8.8) }.to raise_error(PrerequisiteChecks::StoreError)
  end
end
