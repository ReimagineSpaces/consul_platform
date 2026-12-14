module PrerequisiteChecks
  # Minimal point-in-polygon and distance helpers for GeoJSON geometries in
  # WGS84 (longitude, latitude). Good enough for small local datasets; a
  # real deployment does these lookups in ArcGIS or PostGIS.
  module Geometry
    METERS_PER_DEGREE_LATITUDE = 110_574.0
    METERS_PER_DEGREE_LONGITUDE_AT_EQUATOR = 111_320.0

    module_function

    def near?(geometry, longitude, latitude, tolerance_m = 0)
      return true if contains?(geometry, longitude, latitude)

      tolerance_m.positive? && distance_m(geometry, longitude, latitude) <= tolerance_m
    end

    def contains?(geometry, longitude, latitude)
      polygons(geometry).any? { |rings| polygon_contains?(rings, longitude, latitude) }
    end

    def distance_m(geometry, longitude, latitude)
      polygons(geometry).flatten(1).flat_map do |ring|
        ring.each_cons(2).map { |from, to| segment_distance_m(from, to, longitude, latitude) }
      end.min || Float::INFINITY
    end

    def polygons(geometry)
      case geometry && geometry["type"]
      when "Polygon" then [geometry["coordinates"]]
      when "MultiPolygon" then geometry["coordinates"]
      else []
      end
    end

    def polygon_contains?(rings, x, y)
      outer, *holes = rings
      ring_contains?(outer, x, y) && holes.none? { |hole| ring_contains?(hole, x, y) }
    end

    # Ray casting
    def ring_contains?(ring, x, y)
      inside = false
      ring.each_cons(2) do |(x1, y1), (x2, y2)|
        if (y1 > y) != (y2 > y) && x < ((x2 - x1) * (y - y1) / (y2 - y1)) + x1
          inside = !inside
        end
      end
      inside
    end

    # Distance from the point to a segment, in an equirectangular projection
    # centred on the point (accurate to well below a meter at city scale).
    def segment_distance_m(from, to, longitude, latitude)
      scale_x = METERS_PER_DEGREE_LONGITUDE_AT_EQUATOR * Math.cos(latitude * Math::PI / 180)
      ax = (from[0] - longitude) * scale_x
      ay = (from[1] - latitude) * METERS_PER_DEGREE_LATITUDE
      bx = (to[0] - longitude) * scale_x
      by = (to[1] - latitude) * METERS_PER_DEGREE_LATITUDE

      dx = bx - ax
      dy = by - ay
      length_squared = (dx * dx) + (dy * dy)
      t = length_squared.zero? ? 0 : (-((ax * dx) + (ay * dy)) / length_squared).clamp(0, 1)

      Math.hypot(ax + (t * dx), ay + (t * dy))
    end
  end
end
