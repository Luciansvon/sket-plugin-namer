# 3-stage visibility controller (Solid, Ghost Wireframe, Hidden)
module PulginNamer
  module Core
    module VisibilityManager
      DICT_NAME = 'pulgin_namer'.freeze
      STATES = %w[solid ghost hidden].freeze

      module_function

      def cycle_state(model, entity_id)
        entity = model.find_entity_by_id(entity_id)
        return nil unless entity

        current = entity.get_attribute(DICT_NAME, 'vis_state', entity.visible? ? 'solid' : 'hidden')
        next_state = STATES[(STATES.index(current).to_i + 1) % STATES.length]
        apply_state(model, entity, next_state)
        next_state
      end

      def apply_state(model, entity, state)
        model.start_operation('Set Visibility State', true)
        write_state(entity, state)
        model.commit_operation
      end

      # Use within an existing SketchUp undo operation, such as an MCP command.
      def write_state(entity, state)
        entity.set_attribute(DICT_NAME, 'vis_state', state)
        entity.visible = (state != 'hidden')
      end

      def unhide_all_deep(model)
        model.start_operation('Unhide All Deep', true)
        count = unhide_recursive(model.entities)
        model.commit_operation
        count
      end

      def unhide_recursive(entities)
        count = 0
        entities.each do |ent|
          unless ent.visible?
            ent.visible = true
            ent.set_attribute(DICT_NAME, 'vis_state', 'solid')
            count += 1
          end
          if ent.is_a?(Sketchup::Group)
            count += unhide_recursive(ent.entities)
          elsif ent.is_a?(Sketchup::ComponentInstance)
            count += unhide_recursive(ent.definition.entities)
          end
        end
        count
      end
    end
  end
end
