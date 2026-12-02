# Geometry inspection helpers for hover HUD
module PulginNamer
  module Core
    module Inspector
      module_function

      def inspect_entity(entity)
        return nil unless entity.respond_to?(:bounds)

        bb = entity.bounds
        {
          id: entity.entityID,
          name: display_name(entity),
          width: Sketchup.format_length(bb.width),
          depth: Sketchup.format_length(bb.depth),
          height: Sketchup.format_length(bb.height)
        }
      end

      def display_name(entity)
        raw = entity.respond_to?(:name) ? entity.name.to_s.strip : ''
        return raw unless raw.empty?
        return entity.definition.name if entity.respond_to?(:definition) && !entity.definition.name.empty?

        'Unnamed Group'
      end
    end
  end
end
