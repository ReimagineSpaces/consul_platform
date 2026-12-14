require "rails_helper"
describe "Proposals index map" do
  it "renders the ArcGIS layer wrapper with a translated label" do
    Setting["feature.map"] = true
    create(:proposal, map_location: build(:map_location))
    get proposals_path
    expect(response.body).to include 'data-arcgis-layer-label="Show ideas from ArcGIS"'
  end
end
