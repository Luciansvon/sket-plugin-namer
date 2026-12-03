# frozen_string_literal: true

# Main bootstrap for Sket Namer (toolbar, HtmlDialog bridge, observers, and MCP ecosystem registration).
require 'sketchup.rb'
require 'json'

require_relative 'core/inspector'
require_relative 'core/namer'
require_relative 'core/visibility_manager'
require_relative 'core/health_scanner'
require_relative 'core/ecosystem_bridge'
require_relative 'viewport/hud_tool'
require_relative 'viewport/object_focus'

module PulginNamer
  class ModelEntitiesObserver < Sketchup::EntitiesObserver
    def onElementAdded(_entities, _entity)
      PulginNamer.schedule_overlay_refresh
      PulginNamer.schedule_panel_refresh
    end

    def onElementModified(_entities, _entity)
      PulginNamer.schedule_overlay_refresh
      PulginNamer.schedule_panel_refresh
    end

    def onElementRemoved(_entities, _entity_id)
      PulginNamer.schedule_overlay_refresh
      PulginNamer.schedule_panel_refresh
    end
  end

  class ModelObserver < Sketchup::ModelObserver
    def onTransactionCommit(_model)
      PulginNamer.schedule_overlay_refresh(immediate: true)
      PulginNamer.schedule_panel_refresh
    end

    def onTransactionUndo(_model)
      PulginNamer.schedule_overlay_refresh(immediate: true)
      PulginNamer.schedule_panel_refresh
    end

    def onTransactionRedo(_model)
      PulginNamer.schedule_overlay_refresh(immediate: true)
      PulginNamer.schedule_panel_refresh
    end
  end

  class AppObserver < Sketchup::AppObserver
    def onNewModel(model)
      PulginNamer.attach_model_observers(model)
      PulginNamer.schedule_panel_refresh(immediate: true)
    end

    alias onOpenModel onNewModel
    alias onActivateModel onNewModel
  end

  class << self
    def activate_hud_tool(sequence_config: nil)
      model = Sketchup.active_model
      return unless model

      @sequence_config_state = sequence_config
      @active_hud = Viewport::HudTool.new(
        sequence_config: sequence_config,
        on_sequence_changed: lambda { |cfg|
          @sequence_config_state = cfg
          push_sequence_status(cfg)
        },
        on_model_edited: lambda {
          refresh_overlay_for(Sketchup.active_model)
          schedule_panel_refresh(immediate: true)
        }
      )
      model.select_tool(@active_hud)
    end

    def toggle_eye_panel
      @dialog ||= create_eye_dialog
      if @dialog.visible?
        @dialog.close
      else
        @dialog.show
      end
    end

    def handle_external_model_change
      model = Sketchup.active_model
      refresh_overlay_for(model) if model && model.valid?
      schedule_panel_refresh(immediate: true)
    end

    def schedule_overlay_refresh(immediate: false)
      model = Sketchup.active_model
      return unless model && model.valid?

      if @overlay_refresh_timer.is_a?(Integer)
        UI.stop_timer(@overlay_refresh_timer)
        @overlay_refresh_timer = nil
      end

      delay = immediate ? 0.04 : 0.18
      @overlay_refresh_timer = UI.start_timer(delay, false) do
        @overlay_refresh_timer = nil
        active = Sketchup.active_model
        refresh_overlay_for(active) if active && active.valid?
      end
    rescue StandardError
      nil
    end

    def schedule_panel_refresh(immediate: false)
      return unless @dialog && @dialog.visible?

      if @refresh_timer.is_a?(Integer)
        UI.stop_timer(@refresh_timer)
        @refresh_timer = nil
      end

      delay = immediate ? 0.05 : 0.25
      @refresh_timer = UI.start_timer(delay, false) do
        @refresh_timer = nil
        refresh_eye_dialog(@dialog) if @dialog && @dialog.visible?
      end
    rescue StandardError
      nil
    end

    def attach_model_observers(model)
      return unless model && model.valid?

      @model_observer ||= ModelObserver.new
      @entities_observer ||= ModelEntitiesObserver.new
      model.remove_observer(@model_observer)
      model.entities.remove_observer(@entities_observer)
      model.add_observer(@model_observer)
      model.entities.add_observer(@entities_observer)
      refresh_overlay_for(model)
    rescue StandardError
      nil
    end

    def ensure_overlay(model)
      return nil unless defined?(Viewport::EcosystemOverlay) && model && model.valid?

      legacy = model.overlays.find { |item| item.overlay_id == Viewport::EcosystemOverlay::LEGACY_FOCUS_ID }
      if legacy
        legacy.enabled = false if legacy.respond_to?(:enabled=)
        legacy.path = nil if legacy.respond_to?(:path=)
      end

      overlay = model.overlays.find { |item| item.overlay_id == Viewport::EcosystemOverlay::ID }
      unless overlay
        overlay = Viewport::EcosystemOverlay.new
        model.overlays.add(overlay)
      end
      @overlay = overlay
      overlay
    rescue StandardError
      nil
    end

    def refresh_overlay_for(model)
      overlay = ensure_overlay(model)
      return unless overlay

      overlay.highlight_unnamed = !!@highlight_unnamed
      overlay.refresh_model_data(model)
      model.active_view&.invalidate
    end

    def clear_focus_callout
      return unless @overlay

      @overlay.focus_path = nil
      @overlay.enabled = @overlay.active?
      @panel_model.active_view.invalidate if @panel_model && @panel_model.valid?
    end

    def focus_model_path(model, path)
      unless path && path.valid? && Core::Inspector.container_entity?(path.leaf)
        return { ok: false, error: 'not_found', message: 'Objek berpindah atau sudah dihapus. Muat ulang daftar.' }
      end

      if path.to_a.any? { |ent| Core::Inspector.read_vis_state(ent) == 'hidden' }
        return {
          ok: false,
          error: 'object_hidden',
          message: 'Objek sedang tersembunyi. Ubah tampilannya ke Utuh atau Tembus dulu agar terlihat.'
        }
      end

      view = model.active_view
      unless Viewport::ObjectFocus.focus(view, path)
        return { ok: false, error: 'empty_geometry', message: 'Objek ini tidak memiliki geometri untuk disorot.' }
      end

      overlay = ensure_overlay(model)
      if overlay
        overlay.focus_path = path
        overlay.refresh_model_data(model)
        view.invalidate
      end

      { ok: true, path: Core::Inspector.instance_path_string(path, path.leaf.persistent_id) }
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
      eye = toolbar_command('Buka Panel Sket Namer', 'eye') { toggle_eye_panel }
      hud = toolbar_command('Aktifkan Sorot 3D & Penama', 'hud') { activate_hud_tool }
      menu = UI.menu('Plugins').add_submenu(PLUGIN_NAME)
      menu.add_item(hud)
      menu.add_item(eye)

      @toolbar = UI::Toolbar.new(PLUGIN_NAME)
      @toolbar.add_item(eye)
      @toolbar.add_item(hud)
      case @toolbar.get_last_state
      when TB_NEVER_SHOWN then @toolbar.show
      when TB_VISIBLE then @toolbar.restore
      end
    end

    def setup_observers
      @app_observer ||= AppObserver.new
      Sketchup.add_observer(@app_observer)
      attach_model_observers(Sketchup.active_model) if Sketchup.active_model
    rescue StandardError
      nil
    end

    def create_eye_dialog
      html_path = File.join(__dir__, 'ui', 'eye_panel.html')
      dlg = UI::HtmlDialog.new(
        dialog_title: PLUGIN_NAME,
        preferences_key: 'com.shint.pulgin_namer.eye_panel',
        scrollable: false,
        resizable: true,
        width: 400,
        height: 640,
        min_width: 350,
        min_height: 480,
        style: UI::HtmlDialog::STYLE_DIALOG
      )
      dlg.set_file(html_path)
      dlg.set_on_closed do
        clear_focus_callout
        if @refresh_timer.is_a?(Integer)
          UI.stop_timer(@refresh_timer)
          @refresh_timer = nil
        end
        @dialog = nil
        @panel_model = nil
      end

      dlg.add_action_callback('refresh_entities') { refresh_eye_dialog(dlg) }
      dlg.add_action_callback('activate_hud_tool') { activate_hud_tool }
      dlg.add_action_callback('clear_focus') do |_ctx|
        clear_focus_callout
        report_focus(dlg, nil, '')
      end
      dlg.add_action_callback('focus_entity') { |_ctx, path| focus_panel_entity(dlg, path) }

      dlg.add_action_callback('select_entity') do |_ctx, path_str|
        with_eye_model(dlg) do |model|
          res = select_paths_in_viewport(model, [path_str.to_s])
          send_action_feedback(dlg, res)
        end
      end

      dlg.add_action_callback('cycle_visibility') do |_ctx, path_str|
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.cycle_state(model, path_str.to_s)
          send_action_feedback(dlg, res)
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('bulk_visibility') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.apply_bulk_state(model, payload['paths'], payload['state'])
          send_action_feedback(dlg, res)
          if res[:ok] && res[:skipped_locked_count].to_i.positive?
            exec_ui(dlg, 'showNotice', {
                      tone: 'info',
                      message: "#{res[:updated_count]} objek diperbarui (#{res[:skipped_locked_count]} terkunci dilewati)."
                    })
          end
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('bulk_select') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          res = select_paths_in_viewport(model, payload['paths'])
          send_action_feedback(dlg, res)
        end
      end

      dlg.add_action_callback('rename_entity') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          entity, _p = Core::Inspector.resolve_target(model, entity_path: payload['path'])
          res = Core::Namer.rename_entity(
            model,
            entity,
            payload['name'],
            rename_definition: !!payload['rename_definition']
          )
          send_action_feedback(dlg, res)
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('drop_entity') do |_ctx, path_str|
        with_eye_model(dlg) do |model|
          entity, inst_path = Core::Inspector.resolve_target(model, entity_path: path_str.to_s)
          res = Core::Namer.drop_to_surface(model, entity, instance_path: inst_path)
          send_action_feedback(dlg, res)
          if res[:ok]
            exec_ui(dlg, 'showNotice', { tone: 'info', message: res[:message].to_s })
          end
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('unhide_all_deep') do |_ctx|
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.unhide_all_deep(model, include_layers: false)
          send_action_feedback(dlg, res)
          if res[:ok] && res[:hidden_layers_count].to_i.positive?
            exec_ui(dlg, 'showNotice', {
                      tone: 'info',
                      message: "Masih ada objek di #{res[:hidden_layers_count]} lapisan/Tag yang mati. Klik Nyalakan Lapisan bila perlu."
                    })
          end
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('unhide_layers') do |_ctx|
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.unhide_all_deep(model, include_layers: true)
          send_action_feedback(dlg, res)
          if res[:ok]
            exec_ui(dlg, 'showNotice', {
                      tone: 'info',
                      message: "#{res[:layers_revealed_count]} lapisan yang mati telah dinyalakan."
                    })
          end
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('toggle_isolate') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          if Core::VisibilityManager.isolation_active?(model)
            res = Core::VisibilityManager.restore_isolation(model)
          else
            targets = Array(payload['paths']).reject(&:empty?)
            targets = model.selection.to_a if targets.empty?
            res = Core::VisibilityManager.isolate_targets(model, targets)
          end
          send_action_feedback(dlg, res)
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('toggle_unnamed_highlight') do |_ctx|
        @highlight_unnamed = !@highlight_unnamed
        model = Sketchup.active_model
        refresh_overlay_for(model) if model && model.valid?
        refresh_eye_dialog(dlg)
      end

      dlg.add_action_callback('save_preset') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.save_preset(model, payload['slot'], payload['label'])
          send_action_feedback(dlg, res)
        end
      end

      dlg.add_action_callback('rename_preset') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.rename_preset(model, payload['slot'], payload['label'])
          send_action_feedback(dlg, res)
        end
      end

      dlg.add_action_callback('delete_preset') do |_ctx, slot|
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.delete_preset(model, slot)
          send_action_feedback(dlg, res)
        end
      end

      dlg.add_action_callback('apply_preset') do |_ctx, slot|
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.apply_preset(model, slot)
          send_action_feedback(dlg, res)
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('switch_ab_option') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.switch_ab_option(model, payload['key'], payload['choice'])
          send_action_feedback(dlg, res)
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('toggle_loose_radar') do |_ctx|
        with_eye_model(dlg) do |model|
          res = Core::VisibilityManager.toggle_loose_radar(model)
          send_action_feedback(dlg, res)
          refresh_overlay_for(model)
          report = Core::HealthScanner.scan(model)
          exec_ui(dlg, 'setHealthReport', report)
        end
      end

      dlg.add_action_callback('select_loose_geometry') do |_ctx|
        with_eye_model(dlg) do |model|
          res = Core::HealthScanner.select_loose_geometry(model)
          send_action_feedback(dlg, res)
          if res[:ok]
            exec_ui(dlg, 'showNotice', { tone: 'info', message: "#{res[:selected_count]} geometri lepas dipilih di layar." })
          end
        end
      end

      dlg.add_action_callback('group_loose_geometry') do |_ctx|
        with_eye_model(dlg) do |model|
          res = Core::HealthScanner.group_loose_geometry(model)
          send_action_feedback(dlg, res)
          if res[:ok]
            exec_ui(dlg, 'showNotice', {
                      tone: 'info',
                      message: "#{res[:grouped_count]} geometri lepas dibungkus jadi grup #{res[:name]}."
                    })
          end
          refresh_overlay_for(model)
          report = Core::HealthScanner.scan(model)
          exec_ui(dlg, 'setHealthReport', report)
        end
      end

      dlg.add_action_callback('start_sequence_mode') do |_ctx, raw|
        payload = parse_json_payload(raw)
        cfg = {
          prefix: payload['prefix'].to_s,
          index: [payload.fetch('index', 1).to_i, 1].max,
          digits: [[payload.fetch('digits', 2).to_i, 1].max, 6].min
        }
        activate_hud_tool(sequence_config: cfg)
        push_sequence_status(cfg)
      end

      dlg.add_action_callback('stop_sequence_mode') do |_ctx|
        @sequence_config_state = nil
        @active_hud&.update_sequence_mode(nil)
        push_sequence_status(nil)
      end

      dlg.add_action_callback('preview_batch_rename') do |_ctx, raw|
        payload = parse_json_payload(raw)
        model = Sketchup.active_model
        targets = selection_targets(model)
        preview = Core::Namer.preview_batch_rename(
          targets,
          pattern: payload['pattern'],
          category: payload['category'],
          start_index: payload.fetch('start_index', 1),
          digits: payload.fetch('digits', 2)
        )
        exec_ui(dlg, 'setBatchPreview', preview)
      end

      dlg.add_action_callback('apply_batch_rename') do |_ctx, raw|
        payload = parse_json_payload(raw)
        with_eye_model(dlg) do |model|
          targets = selection_targets(model)
          res = Core::Namer.apply_batch_rename(
            model,
            targets,
            pattern: payload['pattern'],
            category: payload['category'],
            start_index: payload.fetch('start_index', 1),
            digits: payload.fetch('digits', 2)
          )
          send_action_feedback(dlg, res)
          if res[:ok]
            exec_ui(dlg, 'showNotice', {
                      tone: 'info',
                      message: "#{res[:renamed_count]} objek berhasil dinamai."
                    })
          end
          refresh_overlay_for(model)
        end
      end

      dlg.add_action_callback('run_health_scan') do |_ctx|
        model = Sketchup.active_model
        report = Core::HealthScanner.scan(model)
        exec_ui(dlg, 'setHealthReport', report)
      end

      dlg
    end

    def selection_targets(model)
      return [] unless model && model.valid?

      prefix = model.respond_to?(:active_path) && model.active_path ? model.active_path.to_a : []
      model.selection.select { |e| e.valid? && Core::Inspector.container_entity?(e) }.map do |ent|
        [ent, Sketchup::InstancePath.new(prefix + [ent])]
      end
    end

    def select_paths_in_viewport(model, raw_paths)
      paths = Array(raw_paths).map(&:to_s).reject(&:empty?)
      return { ok: false, error: 'invalid_arguments', message: 'Tidak ada objek untuk dipilih.' } if paths.empty?

      active_set = model.respond_to?(:active_entities) ? model.active_entities : model.entities
      selected = []
      seen = {}
      fell_back_to_parent = false

      paths.each do |path_str|
        inst_path = Core::Inspector.resolve_path(model, path_str)
        next unless inst_path && inst_path.valid?

        target = if active_set.include?(inst_path.leaf)
                   inst_path.leaf
                 else
                   fell_back_to_parent = true
                   inst_path.to_a.reverse.find { |ent| ent.valid? && active_set.include?(ent) }
                 end
        next unless target && target.valid? && !seen[target.entityID]

        seen[target.entityID] = true
        selected << target
      end

      if selected.empty?
        return {
          ok: false,
          error: 'not_in_active_context',
          message: 'Objek berada di luar grup yang sedang kamu buka. Keluar dari edit grup dulu untuk memilihnya.'
        }
      end

      model.selection.clear
      model.selection.add(selected)
      model.active_view&.invalidate
      if fell_back_to_parent
        return {
          ok: true,
          selected_count: selected.length,
          message: 'Dipilih grup induknya di konteks aktif (klik 2x grup induk untuk masuk).'
        }
      end

      { ok: true, selected_count: selected.length }
    end

    def with_eye_model(dialog)
      model = Sketchup.active_model
      unless model && model.valid?
        exec_ui(dialog, 'showNotice', { tone: 'error', message: 'Buka model SketchUp terlebih dahulu.' })
        refresh_eye_dialog(dialog)
        return
      end

      @panel_model = model
      yield model
      refresh_eye_dialog(dialog)
    rescue StandardError => error
      show_eye_error(dialog, error)
    end

    def refresh_eye_dialog(dialog)
      model = Sketchup.active_model
      clear_focus_callout unless model.equal?(@panel_model)
      @panel_model = model

      items = @panel_model && @panel_model.valid? ? Core::Inspector.collect_hierarchy(@panel_model) : []
      payload = {
        items: items.map { |i| format_ui_item(i) },
        isolationActive: Core::VisibilityManager.isolation_active?(@panel_model),
        looseRadarActive: Core::VisibilityManager.loose_radar_active?(@panel_model),
        highlightUnnamed: !!@highlight_unnamed,
        presets: Core::VisibilityManager.list_presets(@panel_model),
        abOptions: Core::VisibilityManager.list_ab_options(@panel_model),
        hiddenLayersCount: Core::VisibilityManager.count_hidden_layer_containers(@panel_model),
        mcpConnected: Core::EcosystemBridge.mcp_connected?,
        modelTitle: @panel_model && @panel_model.valid? ? (@panel_model.title.empty? ? 'Model Tanpa Judul' : @panel_model.title) : nil,
        sequenceConfig: @sequence_config_state
      }
      exec_ui(dialog, 'setState', payload)
    rescue StandardError => error
      show_eye_error(dialog, error)
    end

    def format_ui_item(item)
      {
        id: item[:id],
        path: item[:path],
        parentPath: item[:parent_path],
        depth: item[:depth],
        hasChildren: item[:has_children],
        type: item[:type],
        context: item[:context],
        name: item[:name],
        rawName: item[:raw_name],
        dims: "#{item[:width]} x #{item[:depth]} x #{item[:height]}",
        widthMm: item[:width_mm],
        depthMm: item[:depth_mm],
        heightMm: item[:height_mm],
        unnamed: item[:unnamed],
        locked: item[:locked],
        sharedDef: item[:shared_definition],
        nonUniformScale: item[:non_uniform_scale],
        oddDimension: item[:odd_dimension],
        visState: item[:vis_state],
        ancestorHidden: item[:ancestor_hidden],
        layerName: item[:layer_name],
        layerHidden: item[:layer_hidden]
      }
    end

    def focus_panel_entity(dialog, path_id)
      model = Sketchup.active_model
      unless model && model.equal?(@panel_model)
        refresh_eye_dialog(dialog)
        return report_focus(dialog, nil, 'Model aktif berubah. Pilih objek dari daftar terbaru.')
      end

      path = Core::Inspector.resolve_path(model, path_id.to_s)
      res = focus_model_path(model, path)
      if res[:ok]
        report_focus(dialog, res[:path], '')
      else
        report_focus(dialog, nil, res[:message])
      end
    rescue StandardError => error
      warn "Sket Namer Focus: #{error.message}"
      report_focus(dialog, nil, 'Gagal memusatkan kamera ke objek. Muat ulang daftar lalu coba lagi.')
    end

    def push_sequence_status(cfg)
      return unless @dialog && @dialog.visible?

      exec_ui(@dialog, 'setSequenceStatus', cfg)
    end

    def send_action_feedback(dialog, res)
      return unless res.is_a?(Hash)

      if res[:ok] == false
        exec_ui(dialog, 'showNotice', { tone: 'error', message: res[:message].to_s })
      elsif res[:message] && !res[:message].to_s.empty?
        exec_ui(dialog, 'showNotice', { tone: 'info', message: res[:message].to_s })
      end
    end

    def report_focus(dialog, path, message)
      clear_focus_callout unless path
      exec_ui(dialog, 'setFocus', { path: path, message: message })
    end

    def show_eye_error(dialog, error)
      warn "Sket Namer Panel: #{error.message}"
      exec_ui(dialog, 'setError', true)
    end

    def exec_ui(dialog, method_name, data)
      return unless dialog && dialog.visible?

      json = JSON.generate(data).gsub("\u2028", '\\u2028').gsub("\u2029", '\\u2029')
      dialog.execute_script("window.PulginNamerUI && window.PulginNamerUI.#{method_name}(#{json});")
    end

    def parse_json_payload(raw)
      return raw if raw.is_a?(Hash)
      return {} unless raw.is_a?(String) && !raw.empty?

      JSON.parse(raw)
    rescue JSON::ParserError
      {}
    end
  end

  unless file_loaded?(__FILE__)
    register_commands
    setup_observers
    Core::EcosystemBridge.register!
    file_loaded(__FILE__)
  end
end
