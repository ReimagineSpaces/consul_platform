class Proposals::MapComponent < ApplicationComponent
  use_helpers :render_map

  def initialize(proposals)
    @proposals = proposals
  end

  def render?
    feature?(:map) && @proposals.any?
  end

  private

    def coordinates
      # Get proposals that have map locations
      proposals_with_locations = @proposals.joins(:map_location)
                                          .includes(:map_location)

      # Convert to JSON data format similar to investments_json_data
      proposals_with_locations.map do |proposal|
        {
          title: proposal.title,
          link: "/proposals/#{proposal.to_param}",
          lat: proposal.map_location.latitude,
          long: proposal.map_location.longitude
        }
      end
    end

    # You might want to add geozone support if proposals use geozones
    def geozones_data
      return [] unless @proposals.joins(:geozone).any?

      geozones = Geozone.joins(:proposals).where(proposals: { id: @proposals.ids }).distinct

      geozones.map do |geozone|
        {
          outline_points: geozone.outline_points,
          color: geozone.color,
          name: geozone.name,
          proposals_count: @proposals.where(geozone: geozone).count
        }
      end
    end

    def arcgis_feature_url
      # Replace with your actual ArcGIS Feature Service URL
      # Format: https://services.arcgis.com/[sharing]/rest/services/[service_name]/FeatureServer/[layer_id]
      "https://services6.arcgis.com/olslpKA3c09g4AWX/arcgis/rest/services/Consul_ideas_bremen/FeatureServer/0"
    end
end
