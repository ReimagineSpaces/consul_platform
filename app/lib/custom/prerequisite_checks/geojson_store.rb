module PrerequisiteChecks
  # Reads constraint and coverage areas from local GeoJSON files. Meant for
  # development and demos; see ArcgisStore for production data.
  class GeojsonStore
    # What the map needs from a feature (app/assets/javascripts/custom/
    # prerequisite_checks.js colours areas by these). Other fields, like the
    # values shown in messages, stay on the server: the GeoJSON is embedded
    # in the page.
    MAP_PROPERTIES = %w[criterion_id status].freeze

    def initialize(config)
      @constraints_path = Rails.root.join(config.fetch("constraints"))
      @coverage_path = config["coverage"].presence && Rails.root.join(config["coverage"])
    end

    def coverage_at(latitude, longitude)
      return {} if coverage.nil?

      feature = coverage["features"].find do |candidate|
        Geometry.contains?(candidate["geometry"], longitude, latitude)
      end
      feature && (feature["properties"] || {})
    end

    def features_at(latitude, longitude, tolerance_m: 0)
      constraints["features"].select do |feature|
        Geometry.near?(feature["geometry"], longitude, latitude, tolerance_m)
      end.map { |feature| feature["properties"] || {} }
    end

    def map_layers
      @map_layers ||= { type: "geojson",
                        constraints: for_map(constraints, MAP_PROPERTIES),
                        coverage: coverage && for_map(coverage, []) }
    end

    private

      def constraints
        @constraints ||= read(@constraints_path)
      end

      def coverage
        return if @coverage_path.nil?

        @coverage ||= read(@coverage_path)
      end

      def for_map(collection, properties)
        collection.merge("features" => collection["features"].map do |feature|
          feature.merge("properties" => (feature["properties"] || {}).slice(*properties))
        end)
      end

      def read(path)
        JSON.parse(File.read(path))
      rescue Errno::ENOENT, JSON::ParserError => e
        raise StoreError, "Cannot read #{path}: #{e.message}"
      end
  end
end
