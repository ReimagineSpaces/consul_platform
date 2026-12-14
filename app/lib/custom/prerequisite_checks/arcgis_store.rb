module PrerequisiteChecks
  # Looks up constraint and coverage areas in ArcGIS Feature Service layers
  # with the REST "query" operation. ArcGIS reprojects the WGS84 point into
  # the layer's coordinate system (inSR=4326).
  class ArcgisStore
    OPEN_TIMEOUT = 3
    TIMEOUT = 5

    attr_reader :constraints_url, :coverage_url

    def initialize(config, connection: nil)
      @constraints_url = config.fetch("constraints_url").delete_suffix("/")
      @coverage_url = config["coverage_url"].presence&.delete_suffix("/")
      @connection = connection
    end

    def coverage_at(latitude, longitude)
      return {} if coverage_url.nil?

      features = query(coverage_url, point_params(latitude, longitude))
      features.first
    end

    def features_at(latitude, longitude, tolerance_m: 0)
      params = point_params(latitude, longitude)
      params.merge!(distance: tolerance_m, units: "esriSRUnit_Meter") if tolerance_m.positive?
      query(constraints_url, params)
    end

    def map_layers
      { type: "arcgis", constraints_url: constraints_url, coverage_url: coverage_url }
    end

    private

      def point_params(latitude, longitude)
        {
          geometry: { x: longitude, y: latitude, spatialReference: { wkid: 4326 }}.to_json,
          geometryType: "esriGeometryPoint",
          inSR: 4326,
          spatialRel: "esriSpatialRelIntersects",
          outFields: "*",
          returnGeometry: false
        }
      end

      def query(url, params)
        response = connection.get("#{url}/query", params.merge(f: "json", token: token).compact)
        raise StoreError, "ArcGIS answered with HTTP #{response.status}" unless response.success?

        body = JSON.parse(response.body)
        # ArcGIS reports most errors with HTTP 200 and an "error" object
        raise StoreError, "ArcGIS error: #{body.dig("error", "message")}" if body["error"]

        Array(body["features"]).map { |feature| feature["attributes"] || {} }
      rescue Faraday::Error, JSON::ParserError => e
        raise StoreError, "ArcGIS request failed: #{e.message}"
      end

      def connection
        @connection ||= Faraday.new do |faraday|
          faraday.options.open_timeout = OPEN_TIMEOUT
          faraday.options.timeout = TIMEOUT
        end
      end

      # A server-side key, kept separate from the browser key in the page's
      # meta tag. Falls back to the browser key; public layers need neither.
      def token
        Rails.application.secrets.arcgis_server_api_key.presence ||
          Rails.application.secrets.arcgis_api_key.presence
      end
  end
end
