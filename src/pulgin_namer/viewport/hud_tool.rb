# Interactive viewport tool rendering hover HUD overlays
module PulginNamer
  module Viewport
    class HudTool
      def activate
        @hovered = nil
        @info = nil
      end

      def onMouseMove(_flags, x, y, view)
        ph = view.pick_helper
        ph.do_pick(x, y)
        picked = ph.best_picked
        if picked != @hovered
          @hovered = picked
          @info = Core::Inspector.inspect_entity(@hovered)
          view.invalidate
        end
      end

      def draw(view)
        return unless @info && @hovered && @hovered.valid?

        label = "#{@info[:name]} | #{@info[:width]} x #{@info[:depth]} x #{@info[:height]}"
        view.draw_text(Geom::Point3d.new(18, 24, 0), label)
      end
    end
  end
end
