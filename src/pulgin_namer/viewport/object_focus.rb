# frozen_string_literal: true

# Camera framing and viewport overlay for Ghost Wireframe, Unnamed Highlighter, and Focus Callout.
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
        radius = [bounds.diagonal.to_f / 2.0, 0.1].max
        distance = if camera.perspective?
                     tangent = Math.tan(camera.fov * Math::PI / 360.0)
                     horizontal = camera.fov_is_height? ? tangent * aspect : tangent
                     vertical = camera.fov_is_height? ? tangent : tangent / aspect
                     radius * 1.18 / Math.sin(Math.atan([horizontal, vertical].min))
                   else
                     radius * 3.0
                   end
        camera.set(center.offset(camera.direction.reverse, distance), center, camera.up)
        camera.height = radius * 2.36 / [aspect, 1.0].min unless camera.perspective?
        view.camera = camera
        view.invalidate
        true
      end

      def world_bounds(path)
        local_bounds = Core::Inspector.local_bounds(path.leaf)
        bounds = Geom::BoundingBox.new
        return bounds unless local_bounds && !local_bounds.empty?

        transformation = path.transformation
        8.times { |index| bounds.add(local_bounds.corner(index).transform(transformation)) }
        bounds
      end
    end

    if defined?(Sketchup::Overlay)
      class EcosystemOverlay < Sketchup::Overlay
        ID = 'com.shint.pulgin_namer.overlay'.freeze
        LEGACY_FOCUS_ID = 'com.shint.pulgin_namer.focus'.freeze
        MAX_EDGES_PER_ENTITY = 2500

        attr_accessor :focus_path, :highlight_unnamed, :ghost_paths

        def initialize
          super(ID, 'Sket Namer Overlay')
          @focus_path = nil
          @highlight_unnamed = false
          @ghost_paths = []
          @unnamed_paths = []
          @edge_cache = {}
        end

        def active?
          (@focus_path && @focus_path.valid?) || @highlight_unnamed || !@ghost_paths.empty?
        end

        def invalidate_cache
          @edge_cache.clear
          @unnamed_paths = []
        end

        def refresh_model_data(model)
          invalidate_cache
          if model && model.valid?
            @ghost_paths = Core::VisibilityManager.collect_ghost_paths(model)
            @unnamed_paths = @highlight_unnamed ? collect_unnamed_paths(model) : []
          else
            @ghost_paths = []
            @unnamed_paths = []
          end
          self.enabled = active?
        end

        def getExtents
          bounds = Geom::BoundingBox.new
          if @focus_path && @focus_path.valid?
            fb = ObjectFocus.world_bounds(@focus_path)
            bounds.add(fb.min, fb.max) unless fb.empty?
          end
          @ghost_paths.each do |path|
            next unless path && path.valid?

            gb = ObjectFocus.world_bounds(path)
            bounds.add(gb.min, gb.max) unless gb.empty?
          end
          @unnamed_paths.each do |path|
            next unless path && path.valid?

            ub = ObjectFocus.world_bounds(path)
            bounds.add(ub.min, ub.max) unless ub.empty?
          end
          bounds
        end

        def draw(view)
          draw_ghost_wireframes(view)
          draw_unnamed_highlights(view) if @highlight_unnamed
          draw_focus_callout(view) if @focus_path && @focus_path.valid?
        end

        private

        def draw_ghost_wireframes(view)
          return if @ghost_paths.empty?

          view.line_width = 1
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(40, 130, 240, 145)

          @ghost_paths.each do |path|
            next unless path && path.valid?

            pts = cached_wireframe_points(path)
            view.draw(GL_LINES, pts) unless pts.empty?
          end
        end

        def draw_unnamed_highlights(view)
          return if @unnamed_paths.empty?

          view.line_width = 2
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(215, 48, 66, 200)

          @unnamed_paths.each do |path|
            next unless path && path.valid?

            pts = box_edge_points(path.leaf, path.transformation)
            view.draw(GL_LINES, pts) unless pts.empty?
          end
        end

        def draw_focus_callout(view)
          bounds = ObjectFocus.world_bounds(@focus_path)
          return if bounds.empty?

          facing = view.camera.eye.vector_to(bounds.center).dot(view.camera.direction)
          return unless facing.positive?

          anchor = view.screen_coords(bounds.center)
          return unless anchor.x.between?(0, view.vpwidth) && anchor.y.between?(0, view.vpheight)

          info = Core::Inspector.inspect_entity(@focus_path.leaf, instance_path: @focus_path)
          return unless info

          name = info[:name].gsub(/[[:cntrl:]]/, ' ')[0, 38]
          dimensions = [info[:width], info[:depth], info[:height]].join(' x ')
          draw_label(view, anchor, name, dimensions)
        end

        def draw_label(view, anchor, name, dimensions)
          origin = Geom::Point3d.new(0, 0, 0)
          tb_name = view.text_bounds(origin, name, bold: true)
          tb_dims = view.text_bounds(origin, dimensions)
          line_h = [[tb_name.height, tb_dims.height].max.ceil + 4, 18].max
          pad_x = 12
          pad_y = 8
          desired_w = [[tb_name.width, tb_dims.width].max.ceil + (pad_x * 2), 200].max
          width = [desired_w, 340, view.vpwidth - 16].min
          height = (pad_y * 2) + (line_h * 2)
          return if width < 80 || view.vpheight < height + 16

          right_side = anchor.x <= view.vpwidth / 2.0
          preferred_x = right_side ? anchor.x + 28 : anchor.x - width - 28
          x = preferred_x.clamp(8, view.vpwidth - width - 8)
          y = (anchor.y - height - 24).clamp(8, view.vpheight - height - 8)
          edge = right_side ? x : x + width

          view.line_width = 2
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(53, 129, 241)
          view.draw2d(GL_LINES, [[anchor.x, anchor.y, 0], [edge, y + (height * 0.72), 0]])
          view.drawing_color = Sketchup::Color.new(11, 31, 58, 242)
          view.draw2d(GL_QUADS, [[x, y, 0], [x + width, y, 0], [x + width, y + height, 0], [x, y + height, 0]])
          view.line_width = 1
          view.drawing_color = Sketchup::Color.new(53, 129, 241, 200)
          view.draw2d(
            GL_LINE_LOOP,
            [[x, y, 0], [x + width, y, 0], [x + width, y + height, 0], [x, y + height, 0]]
          )

          text_width = width - (pad_x * 2)
          draw_line(view, x + pad_x, y + pad_y, name, text_width, bold: true, color: 'white')
          draw_line(view, x + pad_x, y + pad_y + line_h, dimensions, text_width, color: Sketchup::Color.new(200, 218, 244))
        end

        def draw_line(view, x, y, text, width, **options)
          point = Geom::Point3d.new(x, y, 0)
          visible = text
          while !visible.empty? && view.text_bounds(point, visible, options).width > width
            visible = "#{visible.delete_suffix('...')[0...-1]}..."
            return if visible == '...'
          end
          view.draw_text(point, visible, options)
        end

        def cached_wireframe_points(path)
          leaf = path.leaf
          tr = path.transformation
          key = [leaf.entityID, tr.to_a]
          return @edge_cache[key] if @edge_cache.key?(key)

          pts = []
          collect_nested_wireframe_points(leaf, tr, pts, MAX_EDGES_PER_ENTITY, {})
          pts = box_edge_points(leaf, tr) if pts.empty?
          @edge_cache[key] = pts
          pts
        end

        def collect_nested_wireframe_points(entity, tr, pts, max_edges, visited_defs)
          defn = entity.respond_to?(:definition) ? entity.definition : nil
          return unless defn

          edges = defn.entities.grep(Sketchup::Edge)
          if (pts.length / 2) + edges.length <= max_edges
            edges.each do |edge|
              pts << edge.start.position.transform(tr)
              pts << edge.end.position.transform(tr)
            end
          elsif !edges.empty?
            pts.concat(box_edge_points(entity, tr))
          end

          return if visited_defs[defn.entityID]

          visited_defs[defn.entityID] = true
          defn.entities.each do |child|
            next unless child && child.valid? && Core::Inspector.container_entity?(child)
            next unless child.visible?

            child_tr = child.respond_to?(:transformation) ? (tr * child.transformation) : tr
            if (pts.length / 2) >= max_edges
              pts.concat(box_edge_points(child, child_tr))
            else
              collect_nested_wireframe_points(child, child_tr, pts, max_edges, visited_defs)
            end
          end
          visited_defs.delete(defn.entityID)
        end

        def box_edge_points(entity, tr)
          bb = Core::Inspector.local_bounds(entity)
          return [] unless bb && bb.valid? && !bb.empty?

          corners = (0..7).map { |i| bb.corner(i).transform(tr) }
          pairs = [
            [0, 1], [1, 3], [3, 2], [2, 0],
            [4, 5], [5, 7], [7, 6], [6, 4],
            [0, 4], [1, 5], [2, 6], [3, 7]
          ]
          pairs.flat_map { |a, b| [corners[a], corners[b]] }
        end

        def collect_unnamed_paths(model)
          out = []
          collect_unnamed_recursive(model.entities, [], out, {})
          out
        end

        def collect_unnamed_recursive(entities, chain, out, visited_defs)
          entities.each do |ent|
            next unless ent && ent.valid? && Core::Inspector.container_entity?(ent) && ent.visible?

            next_chain = chain + [ent]
            if ent.name.to_s.strip.empty?
              out << Sketchup::InstancePath.new(next_chain)
            end
            defn = ent.respond_to?(:definition) ? ent.definition : nil
            next unless defn && !visited_defs[defn.entityID]

            visited_defs[defn.entityID] = true
            collect_unnamed_recursive(defn.entities, next_chain, out, visited_defs)
            visited_defs.delete(defn.entityID)
          end
        end
      end
    end
  end
end
