# Main bootstrap for Pulgin Namer
require 'sketchup.rb'
require 'json'

require_relative 'core/inspector'
require_relative 'core/namer'
require_relative 'core/visibility_manager'
require_relative 'core/health_scanner'
require_relative 'viewport/hud_tool'
require_relative 'viewport/object_focus'

# Coordinates toolbar commands, HtmlDialog lifecycle, and active HUD tool activation.
module PulginNamer
  class << self
    def activate_hud_tool
      Sketchup.active_model&.select_tool(Viewport::HudTool.new)
    end

    def toggle_eye_panel
      @dialog ||= create_eye_dialog
      @dialog.visible? ? @dialog.close : @dialog.show
    end

    private

    def toolbar_command(label, icon, &action)
      command = UI::Command.new(label, &action)
      command.tooltip = label
      command.small_icon = File.join(__dir__, 'ui', 'icons', "#{icon}-16.png")
      command.large_icon = File.join(__dir__, 'ui', 'icons', "#{icon}-24.png")
      command
    end

    def register_commands
      eye = toolbar_command('Toggle Eye Visibility Panel', 'eye') { toggle_eye_panel }
      hud = toolbar_command('Activate Hover HUD & Namer', 'hud') { activate_hud_tool }
      menu = UI.menu('Plugins').add_submenu(PLUGIN_NAME)
      menu.add_item(hud)
      menu.add_item(eye)

      @toolbar = UI::Toolbar.new('Pulgin Namer')
      @toolbar.add_item(eye)
      @toolbar.add_item(hud)
      case @toolbar.get_last_state
      when TB_NEVER_SHOWN then @toolbar.show
      when TB_VISIBLE then @toolbar.restore
      end
    end

    def create_eye_dialog
      html_path = File.join(__dir__, 'ui', 'eye_panel.html')
      dlg = UI::HtmlDialog.new(
        dialog_title: 'Pulgin Namer - Eye Visibility',
        preferences_key: 'com.shint.pulgin_namer.eye_panel',
        scrollable: true,
        resizable: true,
        width: 340,
        height: 540,
        style: UI::HtmlDialog::STYLE_DIALOG
      )
      dlg.set_file(html_path)
      dlg.set_on_closed do
        clear_focus_callout
        @dialog = nil
        @panel_model = nil
      end
      dlg.add_action_callback('refresh_entities') { refresh_eye_dialog(dlg) }
      dlg.add_action_callback('focus_entity') { |_ctx, path| focus_panel_entity(dlg, path) }
      dlg.add_action_callback('toggle_visibility') do |_ctx, persistent_id|
        with_eye_model(dlg) do |model|
          entity = model.find_entity_by_persistent_id(Integer(persistent_id, 10))
          next unless panel_entity?(entity) && entity.valid?

          state = entity.visible? ? 'hidden' : 'solid'
          Core::VisibilityManager.apply_state(model, entity, state)
        end
      end
      dlg.add_action_callback('unhide_all_deep') do |_ctx|
        with_eye_model(dlg) { |model| Core::VisibilityManager.unhide_all_deep(model) }
      end
      dlg
    end

    def with_eye_model(dialog)
      model = Sketchup.active_model
      yield model if model && model.equal?(@panel_model)
      refresh_eye_dialog(dialog)
    rescue StandardError => error
      show_eye_error(dialog, error)
    end

    def refresh_eye_dialog(dialog)
      model = Sketchup.active_model
      clear_focus_callout unless model.equal?(@panel_model)
      @panel_model = model
      items = @panel_model ? panel_entities(@panel_model.entities) : []
      # Escape Unicode line separators for older HtmlDialog JavaScript engines.
      json = JSON.generate(items).gsub("\u2028", '\\u2028').gsub("\u2029", '\\u2029')
      dialog.execute_script("window.PulginNamerUI.setEntities(#{json})")
    rescue StandardError => error
      show_eye_error(dialog, error)
    end

    def panel_entities(root)
      items = []
      pending = [[root, [], []]]
      until pending.empty?
        entities, parents, parent_names = pending.pop
        entities.each do |entity|
          next unless panel_entity?(entity) && entity.valid?

          id = entity.persistent_id
          path = parents + [id]
          info = Core::Inspector.inspect_entity(entity)
          items << {
            id: id.to_s,
            path: path.join('.'),
            context: parent_names.join(' / '),
            name: info[:name],
            dims: info.values_at(:width, :depth, :height).join(' × '),
            unnamed: entity.name.to_s.strip.empty?,
            visState: entity.visible? ? 'solid' : 'hidden'
          }
          children = entity.is_a?(Sketchup::Group) ? entity.entities : entity.definition.entities
          pending << [children, path, parent_names + [info[:name]]]
        end
      end
      items
    end

    def focus_panel_entity(dialog, path_id)
      model = Sketchup.active_model
      unless model && model.equal?(@panel_model)
        refresh_eye_dialog(dialog)
        return report_focus(dialog, nil, 'Model changed. Choose an object from the refreshed list.')
      end

      path = model.instance_path_from_pid_path(path_id)
      unless path&.valid? && panel_entity?(path.leaf)
        return report_focus(dialog, nil, 'Object moved or was deleted. Refresh the list.')
      end

      view = model.active_view
      unless Viewport::ObjectFocus.focus(view, path)
        return report_focus(dialog, nil, 'This object has no geometry to frame.')
      end

      if defined?(Viewport::FocusCallout)
        @focus_overlay = model.overlays.find { |item| item.overlay_id == Viewport::FocusCallout::ID }
        unless @focus_overlay
          @focus_overlay = Viewport::FocusCallout.new
          model.overlays.add(@focus_overlay)
        end
        @focus_overlay.path = path
        @focus_overlay.enabled = true
        view.invalidate
      end
      report_focus(dialog, path_id, '')
    rescue StandardError => error
      warn "Pulgin Namer Focus: #{error.message}"
      report_focus(dialog, nil, 'Could not focus the object. Refresh the list and try again.')
    end

    def clear_focus_callout
      return unless @focus_overlay

      @focus_overlay.path = nil
      @focus_overlay = nil
      @panel_model.active_view.invalidate if @panel_model&.valid?
    end

    def report_focus(dialog, path, message)
      clear_focus_callout unless path
      dialog.execute_script("window.PulginNamerUI.setFocus(#{JSON.generate(path)}, #{JSON.generate(message)})")
    end

    def panel_entity?(entity)
      entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
    end

    def show_eye_error(dialog, error)
      warn "Pulgin Namer Eye Visibility: #{error.message}"
      dialog.execute_script('window.PulginNamerUI.setError(true)')
    end
  end

  unless file_loaded?(__FILE__)
    register_commands
    file_loaded(__FILE__)
  end
end
