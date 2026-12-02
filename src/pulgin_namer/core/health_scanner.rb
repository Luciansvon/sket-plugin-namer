# Model hygiene diagnostics (loose geometry, reversed faces, origin outliers)
module PulginNamer
  module Core
    module HealthScanner
      module_function

      def count_loose_geometry(entities)
        entities.count { |e| e.is_a?(Sketchup::Edge) || e.is_a?(Sketchup::Face) }
      end
    end
  end
end
