# Main bootstrap for Pulgin Namer
require 'sketchup.rb'

require_relative 'core/inspector'
require_relative 'core/namer'
require_relative 'core/visibility_manager'
require_relative 'core/health_scanner'
require_relative 'viewport/hud_tool'

# Coordinates toolbar commands, HtmlDialog lifecycle, and active HUD tool activation.
module PulginNamer
  class << self
    def activate_hud_tool
      Sketchup.active_model.select_tool(Viewport::HudTool.new)
    end

    def toggle_eye_panel
      @dialog ||= create_eye_dialog
      @dialog.visible? ? @dialog.close : @dialog.show
    end

    private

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
      dlg.add_action_callback('cycle_visibility') do |_ctx, entity_id|
        Core::VisibilityManager.cycle_state(Sketchup.active_model, entity_id.to_i)
      end
      dlg.add_action_callback('unhide_all_deep') do |_ctx|
        Core::VisibilityManager.unhide_all_deep(Sketchup.active_model)
      end
      dlg
    end
  end

  unless file_loaded?(__FILE__)
    menu = UI.menu('Plugins').add_submenu(PLUGIN_NAME)
    menu.add_item('Activate Hover HUD & Namer') { activate_hud_tool }
    menu.add_item('Toggle Eye Visibility Panel') { toggle_eye_panel }
    file_loaded(__FILE__)
  end
end
