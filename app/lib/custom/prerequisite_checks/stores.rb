module PrerequisiteChecks
  # A store answers two questions for a point (WGS84 latitude/longitude):
  #
  #   coverage_at(lat, lng)               -> attributes of the coverage area
  #                                          containing the point, or nil
  #   features_at(lat, lng, tolerance_m:) -> attributes of all constraint
  #                                          areas at the point
  #
  # and tells the browser how to draw its layers (#map_layers).
  module Stores
    def self.build(config)
      case config["type"]
      when "geojson" then GeojsonStore.new(config)
      when "arcgis" then ArcgisStore.new(config)
      else raise Error, "Unknown prerequisite check store type: #{config["type"].inspect}"
      end
    end
  end
end
