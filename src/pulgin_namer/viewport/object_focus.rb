module PulginNamer
  module Viewport
    module ObjectFocus
      module_function

      def focus(view, path)
        bounds = world_bounds(path)
        return false if bounds.empty?

        camera = view.camera
        center = bounds.center
        aspect = camera.aspect_ratio
        aspect = view.vpwidth.to_f / [view.vpheight, 1].max unless aspect.positive?
        aspect = [aspect, 0.01].max
        radius = [bounds.diagonal.to_f / 2, 0.1].max
        distance = if camera.perspective?
                     tangent = Math.tan(camera.fov * Math::PI / 360)
                     horizontal = camera.fov_is_height? ? tangent * aspect : tangent
                     vertical = camera.fov_is_height? ? tangent : tangent / aspect
                     radius * 1.18 / Math.sin(Math.atan([horizontal, vertical].min))
                   else
                     radius * 3
                   end
        camera.set(center.offset(camera.direction.reverse, distance), center, camera.up)
        camera.height = radius * 2.36 / [aspect, 1].min unless camera.perspective?
        view.camera = camera
        view.invalidate
        true
      end

      def world_bounds(path)
        local_bounds = path.leaf.definition.bounds
        bounds = Geom::BoundingBox.new
        return bounds if local_bounds.empty?

        transformation = path.transformation
        8.times { |index| bounds.add(local_bounds.corner(index).transform(transformation)) }
        bounds
      end
    end

    if defined?(Sketchup::Overlay)
      class FocusCallout < Sketchup::Overlay
        ID = 'com.shint.pulgin_namer.focus'.freeze
        attr_accessor :path

        def initialize
          super(ID, 'Pulgin Namer Focus')
        end

        def draw(view)
          return unless path&.valid?

          bounds = ObjectFocus.world_bounds(path)
          return if bounds.empty?

          facing = view.camera.eye.vector_to(bounds.center).dot(view.camera.direction)
          return unless facing.positive?

          anchor = view.screen_coords(bounds.center)
          return unless anchor.x.between?(0, view.vpwidth) && anchor.y.between?(0, view.vpheight)

          info = Core::Inspector.inspect_entity(path.leaf)
          name = info[:name].gsub(/[[:cntrl:]]/, ' ')[0, 35]
          dimensions = info.values_at(:width, :depth, :height).join(' × ')
          draw_label(view, anchor, name, dimensions)
        end

        private

        def draw_label(view, anchor, name, dimensions)
          width = [248, view.vpwidth - 16].min
          return if width < 80 || view.vpheight < 66

          right_side = anchor.x <= view.vpwidth / 2
          preferred_x = right_side ? anchor.x + 28 : anchor.x - width - 28
          x = preferred_x.clamp(8, view.vpwidth - width - 8)
          y = (anchor.y - 80).clamp(8, view.vpheight - 58)
          edge = right_side ? x : x + width
          view.line_width = 2
          view.drawing_color = Sketchup::Color.new(53, 129, 241)
          view.draw2d(GL_LINES, [[anchor.x, anchor.y, 0], [edge, y + 36, 0]])
          view.drawing_color = Sketchup::Color.new(20, 34, 56)
          view.draw2d(GL_QUADS, [[x, y, 0], [x + width, y, 0], [x + width, y + 50, 0], [x, y + 50, 0]])
          text_width = width - 20
          draw_line(view, x + 10, y + 6, name, text_width, bold: true, color: 'white')
          draw_line(view, x + 10, y + 27, dimensions, text_width, color: Sketchup::Color.new(200, 218, 244))
        end

        def draw_line(view, x, y, text, width, **options)
          point = Geom::Point3d.new(x, y, 0)
          visible = text
          while !visible.empty? && view.text_bounds(point, visible, options).width > width
            visible = "#{visible.delete_suffix('…')[0...-1]}…"
            return if visible == '…'
          end
          view.draw_text(point, visible, options)
        end
      end
    end
  end
end
