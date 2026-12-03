# frozen_string_literal: true

# Plug-and-play registration into the shared SketchUp MCP Ecosystem Hub.
module PulginNamer
  module Core
    module EcosystemBridge
      module_function

      def register!
        return false if @registered

        spec = {
          id: PulginNamer::PLUGIN_ID,
          name: PulginNamer::PLUGIN_NAME,
          version: PulginNamer::PLUGIN_VERSION,
          description: 'Penamaan grup/komponen, meteran sorot kursor, tampilan 3 tahap (utuh/tembus/sembunyi), isolasi bersarang, jatuhkan ke permukaan, opsi A/B, dan pemindai kerapian model.',
          on_model_changed: lambda do |_model, _command|
            PulginNamer.handle_external_model_change
          end,
          tools: [
            {
              name: 'inspect_object',
              description: 'Baca nama, ukuran nyata (mm & satuan aktif), jalur induk, material, status tampilan, dan peringatan skala.',
              writes_model: false,
              parameters: {
                entity_path: 'Jalur persistent_id dipisah titik (misal "12.45"), opsional.',
                group_id: 'ID grup tingkat teratas (alternatif dari entity_path), opsional. Kosongkan keduanya untuk daftar hierarki ringkas.'
              },
              handler: method(:tool_inspect_object)
            },
            {
              name: 'rename_sequence',
              description: 'Ganti nama satu objek langsung atau beri nama beruntun dengan awalan dan nomor urut.',
              writes_model: true,
              auto_undo: true,
              parameters: {
                entity_path: 'Jalur persistent_id objek, opsional.',
                group_id: 'ID grup tingkat teratas, opsional.',
                name: 'Nama baru langsung (isi ini untuk ganti nama tunggal).',
                prefix: 'Awalan penamaan beruntun (misal "Pintu_").',
                index: 'Nomor urut awal (bawaan 1).',
                digits: 'Jumlah digit nol di depan (bawaan 2).',
                rename_definition: 'Opsional boolean: true untuk ikut mengubah nama definisi komponen.'
              },
              handler: method(:tool_rename_sequence)
            },
            {
              name: 'batch_rename',
              description: 'Terapkan penamaan massal berpola seperti [Kategori]_[PxLxT]_[Urut] ke beberapa objek.',
              writes_model: true,
              auto_undo: true,
              parameters: {
                entity_paths: 'Daftar jalur objek yang akan dinamai.',
                group_ids: 'Daftar ID grup tingkat teratas (alternatif entity_paths).',
                pattern: 'Pola nama (bawaan "[Kategori]_[PxLxT]_[Urut]").',
                category: 'Label kategori untuk token [Kategori].',
                start_index: 'Nomor urut awal (bawaan 1).',
                digits: 'Jumlah digit (bawaan 2).'
              },
              handler: method(:tool_batch_rename)
            },
            {
              name: 'set_visibility',
              description: 'Atur tampilan objek: solid (utuh), ghost (tembus pandang non-destruktif), atau hidden (tersembunyi).',
              writes_model: true,
              auto_undo: true,
              parameters: {
                entity_path: 'Jalur persistent_id objek.',
                group_id: 'ID grup tingkat teratas.',
                state: 'Salah satu: solid, ghost, hidden.',
                visible: 'Alternatif boolean dari state (true = solid, false = hidden).'
              },
              handler: method(:tool_set_visibility)
            },
            {
              name: 'unhide_all_deep',
              description: 'Tampilkan kembali semua objek tersembunyi dan tembus pandang di seluruh kedalaman hierarki model.',
              writes_model: true,
              auto_undo: true,
              parameters: {
                include_layers: 'Opsional boolean: true untuk ikut menyalakan lapisan/Tag yang mati.'
              },
              handler: method(:tool_unhide_all_deep)
            },
            {
              name: 'focus_object',
              description: 'Pusatkan kamera SketchUp ke objek target dan tampilkan label fokus 3D, atau bersihkan sorotan.',
              writes_model: false,
              parameters: {
                entity_path: 'Jalur persistent_id objek.',
                group_id: 'ID grup tingkat teratas.',
                clear: 'Set true untuk menghapus label fokus aktif.'
              },
              handler: method(:tool_focus_object)
            },
            {
              name: 'health_scan',
              description: 'Pindai kerapian model: geometri lepas, bidang terbalik, objek tanpa nama, outlier jarak, dan skala tidak seragam.',
              writes_model: false,
              parameters: {},
              handler: method(:tool_health_scan)
            },
            {
              name: 'isolate_objects',
              description: 'Isolasi satu atau beberapa objek (termasuk bersarang di dalam grup) atau pulihkan tampilan sebelumnya.',
              writes_model: true,
              auto_undo: true,
              parameters: {
                entity_paths: 'Daftar jalur objek untuk diisolasi.',
                group_ids: 'Daftar ID grup tingkat teratas.',
                restore: 'Set true untuk keluar dari mode isolasi dan mengembalikan tampilan semula.'
              },
              handler: method(:tool_isolate_objects)
            },
            {
              name: 'drop_to_surface',
              description: 'Jatuhkan objek yang melayang atau tertanam agar menempel rapi ke permukaan di bawahnya.',
              writes_model: true,
              auto_undo: true,
              parameters: {
                entity_path: 'Jalur persistent_id objek.',
                group_id: 'ID grup tingkat teratas.'
              },
              handler: method(:tool_drop_to_surface)
            },
            {
              name: 'switch_ab_option',
              description: 'Ganti pasangan desain Opsi A/B (akhiran _A dan _B) atau lihat daftar pasangan Opsi A/B.',
              writes_model: true,
              auto_undo: true,
              parameters: {
                key: 'Kunci atau nama dasar pasangan (kosongkan untuk melihat daftar pasangan).',
                choice: 'Pilihan aktif: A atau B.'
              },
              handler: method(:tool_switch_ab_option)
            },
            {
              name: 'group_loose_geometry',
              description: 'Bungkus seluruh garis dan bidang lepas di lapisan utama model menjadi satu grup rapi.',
              writes_model: true,
              auto_undo: true,
              parameters: {
                name: 'Nama grup baru (bawaan "Geometri_Lepas").'
              },
              handler: method(:tool_group_loose_geometry)
            }
          ]
        }

        queue = ($BIMA_SKETCHUP_MCP_REGISTRY_QUEUE ||= [])
        queue << spec
        if defined?(Luciansvon::SketchUpMcp::Registry) &&
           Luciansvon::SketchUpMcp::Registry.respond_to?(:flush_queue)
          Luciansvon::SketchUpMcp::Registry.flush_queue
        end
        @registered = true
      end

      def mcp_connected?
        defined?(Luciansvon::SketchUpMcp::Registry) &&
          Luciansvon::SketchUpMcp::Registry.respond_to?(:registered?) &&
          Luciansvon::SketchUpMcp::Registry.registered?(PulginNamer::PLUGIN_ID)
      end

      def tool_inspect_object(model, args)
        entity_path = args['entity_path']
        group_id = args['group_id']
        if (entity_path.nil? || entity_path.to_s.strip.empty?) && (group_id.nil? || group_id.to_s.strip.empty?)
          items = Inspector.collect_hierarchy(model)
          return { 'total' => items.length, 'items' => stringify_keys(items.first(200)) }
        end

        entity, path = Inspector.resolve_target(model, entity_path: entity_path, group_id: group_id)
        raise_tool_error('not_found', 'Objek tidak ditemukan di model aktif.') unless entity

        info = Inspector.inspect_entity(entity, instance_path: path)
        stringify_keys(info)
      end

      def tool_rename_sequence(model, args)
        entity, _path = Inspector.resolve_target(
          model,
          entity_path: args['entity_path'],
          group_id: args['group_id']
        )
        raise_tool_error('not_found', 'Objek target tidak ditemukan.') unless entity

        target_name = if args['name'] && !args['name'].to_s.strip.empty?
                        args['name'].to_s.strip
                      else
                        prefix = args['prefix'].to_s
                        raise_tool_error('invalid_arguments', 'Isi name atau prefix untuk penamaan.') if prefix.empty?
                        index = args.fetch('index', 1).to_i
                        digits = args.fetch('digits', 2).to_i
                        Namer.format_sequence(prefix, index, digits)
                      end

        res = Namer.rename_entity(
          model,
          entity,
          target_name,
          manage_operation: false,
          rename_definition: args['rename_definition'] == true
        )
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.handle_external_model_change
        stringify_keys(res)
      end

      def tool_batch_rename(model, args)
        paths = Array(args['entity_paths'])
        gids = Array(args['group_ids'])
        targets = []
        paths.each do |p|
          ent, inst_path = Inspector.resolve_target(model, entity_path: p)
          targets << [ent, inst_path] if ent
        end
        gids.each do |gid|
          ent, inst_path = Inspector.resolve_target(model, group_id: gid)
          targets << [ent, inst_path] if ent
        end
        raise_tool_error('not_found', 'Tidak ada objek valid yang cocok untuk penamaan massal.') if targets.empty?

        res = Namer.apply_batch_rename(
          model,
          targets,
          pattern: args.fetch('pattern', '[Kategori]_[PxLxT]_[Urut]'),
          category: args.fetch('category', 'Objek'),
          start_index: args.fetch('start_index', 1),
          digits: args.fetch('digits', 2),
          manage_operation: false
        )
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.handle_external_model_change
        stringify_keys(res)
      end

      def tool_set_visibility(model, args)
        entity, path = Inspector.resolve_target(
          model,
          entity_path: args['entity_path'],
          group_id: args['group_id']
        )
        raise_tool_error('not_found', 'Objek target tidak ditemukan.') unless entity

        state = args['state']
        if state.nil? && args.key?('visible')
          state = args['visible'] ? 'solid' : 'hidden'
        end
        raise_tool_error('invalid_arguments', 'Isi state (solid/ghost/hidden) atau visible (true/false).') if state.nil?

        res = VisibilityManager.apply_state(model, entity, state, manage_operation: false)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.refresh_overlay_for(model)
        PulginNamer.handle_external_model_change
        out = stringify_keys(res)
        out['path'] = path ? Inspector.instance_path_string(path, res[:id]) : res[:id]
        out
      end

      def tool_unhide_all_deep(model, args)
        include_layers = args.is_a?(Hash) && args['include_layers'] == true
        res = VisibilityManager.unhide_all_deep(model, include_layers: include_layers, manage_operation: false)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.refresh_overlay_for(model)
        PulginNamer.handle_external_model_change
        stringify_keys(res)
      end

      def tool_focus_object(model, args)
        if args['clear'] == true
          PulginNamer.clear_focus_callout
          return { 'cleared' => true }
        end

        entity, path = Inspector.resolve_target(
          model,
          entity_path: args['entity_path'],
          group_id: args['group_id']
        )
        raise_tool_error('not_found', 'Objek target tidak ditemukan.') unless entity && path

        res = PulginNamer.focus_model_path(model, path)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        stringify_keys(res)
      end

      def tool_health_scan(model, _args)
        res = HealthScanner.scan(model)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        stringify_keys(res)
      end

      def tool_isolate_objects(model, args)
        if args['restore'] == true
          res = VisibilityManager.restore_isolation(model, manage_operation: false)
          raise_tool_error(res[:error], res[:message]) unless res[:ok]

          PulginNamer.refresh_overlay_for(model)
          PulginNamer.handle_external_model_change
          return stringify_keys(res)
        end

        targets = []
        Array(args['entity_paths']).each do |p|
          _ent, inst_path = Inspector.resolve_target(model, entity_path: p)
          targets << inst_path if inst_path
        end
        Array(args['group_ids']).each do |gid|
          _ent, inst_path = Inspector.resolve_target(model, group_id: gid)
          targets << inst_path if inst_path
        end
        targets = model.selection.to_a if targets.empty?

        res = VisibilityManager.isolate_targets(model, targets, manage_operation: false)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.refresh_overlay_for(model)
        PulginNamer.handle_external_model_change
        stringify_keys(res)
      end

      def tool_drop_to_surface(model, args)
        entity, path = Inspector.resolve_target(
          model,
          entity_path: args['entity_path'],
          group_id: args['group_id']
        )
        raise_tool_error('not_found', 'Objek target tidak ditemukan.') unless entity

        res = Namer.drop_to_surface(model, entity, instance_path: path, manage_operation: false)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.handle_external_model_change
        stringify_keys(res)
      end

      def tool_switch_ab_option(model, args)
        key = args['key'].to_s.strip
        if key.empty?
          opts = VisibilityManager.list_ab_options(model)
          return { 'options' => stringify_keys(opts) }
        end

        res = VisibilityManager.switch_ab_option(model, key, args['choice'], manage_operation: false)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.refresh_overlay_for(model)
        PulginNamer.handle_external_model_change
        stringify_keys(res)
      end

      def tool_group_loose_geometry(model, args)
        name = args['name'].to_s.strip
        name = 'Geometri_Lepas' if name.empty?
        res = HealthScanner.group_loose_geometry(model, name, manage_operation: false)
        raise_tool_error(res[:error], res[:message]) unless res[:ok]

        PulginNamer.handle_external_model_change
        stringify_keys(res)
      end

      def raise_tool_error(code, message)
        if defined?(Luciansvon::SketchUpMcp::CommandError)
          raise Luciansvon::SketchUpMcp::CommandError.new(code.to_s, message.to_s)
        end
        raise StandardError, "#{code}: #{message}"
      end

      def stringify_keys(obj)
        case obj
        when Hash
          obj.each_with_object({}) { |(k, v), acc| acc[k.to_s] = stringify_keys(v) }
        when Array
          obj.map { |item| stringify_keys(item) }
        else
          obj
        end
      end
    end
  end
end
