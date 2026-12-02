# Structured naming and sequential barcode scanner logic
module PulginNamer
  module Core
    module Namer
      module_function

      def rename_entity(model, entity, new_name)
        return false unless entity && entity.respond_to?(:name=)

        model.start_operation('Rename Entity', true)
        entity.name = new_name.to_s.strip
        model.commit_operation
        true
      end

      def format_sequence(prefix, index, digits = 2)
        format('%s%0*d', prefix, digits, index)
      end
    end
  end
end
