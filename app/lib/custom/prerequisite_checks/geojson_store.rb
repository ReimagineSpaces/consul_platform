module PrerequisiteChecks
  # Reads constraint and coverage areas from local GeoJSON files. Meant for
  # development and demos; see ArcgisStore for production data.
  class GeojsonStore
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
      { type: "geojson", constraints: constraints, coverage: coverage }
    end

    private

      def constraints
        @constraints ||= read(@constraints_path)
      end

      def coverage
        return if @coverage_path.nil?

        @coverage ||= read(@coverage_path)
      end

      def read(path)
        JSON.parse(File.read(path))
      rescue Errno::ENOENT, JSON::ParserError => e
        raise StoreError, "Cannot read #{path}: #{e.message}"
      end
  end
end
