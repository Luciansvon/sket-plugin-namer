# frozen_string_literal: true

# Headless unit tests for Sket Namer core modules and plug-and-play MCP ecosystem registration.
require 'minitest/autorun'

# Minimal SketchUp API stub for running core logic tests outside SketchUp Desktop.
unless defined?(Sketchup)
  module Geom
    class Vector3d
      attr_reader :x, :y, :z

      def initialize(x = 0.0, y = 0.0, z = 0.0)
        @x = x.to_f
        @y = y.to_f
        @z = z.to_f
      end

      def transform(tr)
        m = tr.to_a
        Vector3d.new(
          (m[0] * @x) + (m[4] * @y) + (m[8] * @z),
          (m[1] * @x) + (m[5] * @y) + (m[9] * @z),
          (m[2] * @x) + (m[6] * @y) + (m[10] * @z)
        )
      end
    end

    class Point3d
      attr_reader :x, :y, :z

      def initialize(x = 0.0, y = 0.0, z = 0.0)
        @x = x.to_f
        @y = y.to_f
        @z = z.to_f
      end

      def transform(tr)
        m = tr.to_a
        Point3d.new(
          (m[0] * @x) + (m[4] * @y) + (m[8] * @z) + m[12],
          (m[1] * @x) + (m[5] * @y) + (m[9] * @z) + m[13],
          (m[2] * @x) + (m[6] * @y) + (m[10] * @z) + m[14]
        )
      end

      def distance(other)
        Math.sqrt(((@x - other.x)**2) + ((@y - other.y)**2) + ((@z - other.z)**2))
      end

      def -(other)
        Point3d.new(@x - other.x, @y - other.y, @z - other.z)
      end

      def length
        Math.sqrt((@x**2) + (@y**2) + (@z**2))
      end

      def dot(other)
        (@x * other.x) + (@y * other.y) + (@z * other.z)
      end
    end

    class BoundingBox
      attr_reader :min, :max

      def initialize
        @points = []
      end

      def add(*pts)
        pts.flatten.each { |p| @points << p }
        recompute
        self
      end

      def empty?
        @points.empty?
      end

      def valid?
        !empty?
      end

      def corner(idx)
        return Point3d.new if empty?

        Point3d.new(
          (idx & 1).zero? ? @min.x : @max.x,
          (idx & 2).zero? ? @min.y : @max.y,
          (idx & 4).zero? ? @min.z : @max.z
        )
      end

      def center
        return Point3d.new if empty?

        Point3d.new((@min.x + @max.x) / 2.0, (@min.y + @max.y) / 2.0, (@min.z + @max.z) / 2.0)
      end

      def diagonal
        return 0.0 if empty?

        @min.distance(@max)
      end

      private

      def recompute
        return if @points.empty?

        xs = @points.map(&:x)
        ys = @points.map(&:y)
        zs = @points.map(&:z)
        @min = Point3d.new(xs.min, ys.min, zs.min)
        @max = Point3d.new(xs.max, ys.max, zs.max)
      end
    end

    class Transformation
      def initialize(matrix = nil)
        @m = (matrix || [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0]).map(&:to_f)
      end

      def to_a
        @m
      end

      def *(other)
        a = @m
        b = other.to_a
        out = Array.new(16, 0.0)
        4.times do |col|
          4.times do |row|
            sum = 0.0
            4.times { |k| sum += a[(k * 4) + row] * b[(col * 4) + k] }
            out[(col * 4) + row] = sum
          end
        end
        Transformation.new(out)
      end

      def inverse
        sx = @m[0].zero? ? 1.0 : 1.0 / @m[0]
        sy = @m[5].zero? ? 1.0 : 1.0 / @m[5]
        sz = @m[10].zero? ? 1.0 : 1.0 / @m[10]
        Transformation.new([
          sx, 0.0, 0.0, 0.0,
          0.0, sy, 0.0, 0.0,
          0.0, 0.0, sz, 0.0,
          -@m[12] * sx, -@m[13] * sy, -@m[14] * sz, 1.0
        ])
      end

      def self.scaling(sx, sy, sz)
        new([sx.to_f, 0.0, 0.0, 0.0, 0.0, sy.to_f, 0.0, 0.0, 0.0, 0.0, sz.to_f, 0.0, 0.0, 0.0, 0.0, 1.0])
      end

      def self.translation(vec)
        new([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, vec.x, vec.y, vec.z, 1.0])
      end
    end
  end

  module Sketchup
    def self.format_length(inches)
      format('%.1f mm', inches.to_f * 25.4)
    end

    class Layer
      attr_accessor :name, :visible

      def initialize(name = 'Untagged', visible = true)
        @name = name
        @visible = visible
      end

      def visible?
        @visible
      end
    end

    class Entity
      attr_reader :entityID, :persistent_id, :model
      attr_accessor :visible, :layer

      @@next_id = 1

      def initialize(model, pid = nil)
        @model = model
        @entityID = @@next_id
        @@next_id += 1
        @persistent_id = pid || @entityID
        @visible = true
        @layer = Layer.new
        @attrs = {}
      end

      def visible?
        @visible
      end

      def valid?
        true
      end

      def get_attribute(dict, key, default = nil)
        (@attrs[dict] && @attrs[dict].key?(key)) ? @attrs[dict][key] : default
      end

      def set_attribute(dict, key, val)
        @attrs[dict] ||= {}
        @attrs[dict][key] = val
      end
    end

    class Edge < Entity
      attr_accessor :faces

      def initialize(model, pid = nil, reversed_map: {})
        super(model, pid)
        @faces = []
        @reversed_map = reversed_map
      end

      def reversed_in?(face)
        !!@reversed_map[face.entityID]
      end
    end

    class Face < Entity
      attr_accessor :material, :back_material
    end

    class Definition
      attr_reader :entityID, :entities, :instances, :bounds
      attr_accessor :name

      @@def_id = 100

      def initialize(name = '', bounds = nil)
        @entityID = @@def_id
        @@def_id += 1
        @name = name
        @entities = []
        @instances = []
        @bounds = bounds || Geom::BoundingBox.new.add(Geom::Point3d.new(0, 0, 0), Geom::Point3d.new(10, 5, 20))
      end
    end

    class Group < Entity
      attr_accessor :name, :transformation, :material, :locked
      attr_reader :definition

      def initialize(model, name: '', pid: nil, tr: Geom::Transformation.new, bounds: nil, locked: false)
        super(model, pid)
        @name = name
        @transformation = tr
        @locked = locked
        @definition = Definition.new('', bounds)
        @definition.instances << self
      end

      def entities
        @definition.entities
      end

      def locked?
        @locked
      end

      def transform!(tr)
        @transformation = tr * @transformation
        true
      end
    end

    class ComponentInstance < Group
      def initialize(model, definition, name: '', pid: nil, tr: Geom::Transformation.new, locked: false)
        super(model, name: name, pid: pid, tr: tr, locked: locked)
        @definition = definition
        @definition.instances << self unless @definition.instances.include?(self)
      end
    end

    class InstancePath
      attr_reader :to_a

      def initialize(arr)
        @to_a = arr
      end

      def leaf
        @to_a.last
      end

      def valid?
        !@to_a.empty? && @to_a.all?(&:valid?)
      end

      def transformation
        @to_a.reduce(Geom::Transformation.new) { |acc, ent| acc * ent.transformation }
      end
    end

    class Selection < Array
      def add(*items)
        items.flatten.each { |i| push(i) unless include?(i) }
      end
    end

    class Entities < Array
      def add_group(items)
        g = Group.new(nil, name: '')
        items.each do |it|
          delete(it)
          g.entities << it
        end
        push(g)
        g
      end
    end

    class Model
      attr_reader :entities, :title, :ops, :selection
      attr_accessor :active_path

      def initialize(title = 'Uji Model')
        @title = title
        @entities = Entities.new
        @selection = Selection.new
        @attrs = {}
        @ops = []
        @active_path = nil
        @raytest_hits = []
      end

      def active_entities
        return @entities unless @active_path && !@active_path.empty?

        @active_path.last.entities
      end

      def valid?
        true
      end

      def get_attribute(dict, key, default = nil)
        (@attrs[dict] && @attrs[dict].key?(key)) ? @attrs[dict][key] : default
      end

      def set_attribute(dict, key, val)
        @attrs[dict] ||= {}
        @attrs[dict][key] = val
      end

      def start_operation(name, _disable_ui = true)
        @ops << [:start, name]
        true
      end

      def commit_operation
        @ops << [:commit]
        true
      end

      def abort_operation
        @ops << [:abort]
        true
      end

      def raytest(_ray, _wysiwyg = true)
        nil
      end
    end
  end
end

module PulginNamer
  PLUGIN_ID = 'pulgin_namer'.freeze
  PLUGIN_NAME = 'Sket Namer'.freeze
  PLUGIN_VERSION = '0.5.0'.freeze

  def self.handle_external_model_change; end
  def self.refresh_overlay_for(_model); end
  def self.clear_focus_callout; end
  def self.focus_model_path(_model, _path); { ok: true }; end
end

require_relative '../src/pulgin_namer/core/inspector'
require_relative '../src/pulgin_namer/core/namer'
require_relative '../src/pulgin_namer/core/visibility_manager'
require_relative '../src/pulgin_namer/core/health_scanner'
require_relative '../src/pulgin_namer/core/ecosystem_bridge'

class SketNamerCoreTests < Minitest::Test
  def setup
    @model = Sketchup::Model.new('Meja Kerja')
    bb = Geom::BoundingBox.new.add(Geom::Point3d.new(0, 0, 0), Geom::Point3d.new(10, 20, 30))
    @g1 = Sketchup::Group.new(@model, name: '', pid: 101, bounds: bb)
    @g2 = Sketchup::Group.new(@model, name: 'Kaki_A', pid: 102, tr: Geom::Transformation.scaling(2, 1, 1), bounds: bb)
    @locked = Sketchup::Group.new(@model, name: 'Terkunci', pid: 103, bounds: bb, locked: true)
    @model.entities << @g1 << @g2 << @locked
  end

  def test_inspector_dimensions_nested_scale_and_odd_mm
    info1 = PulginNamer::Core::Inspector.inspect_entity(@g1)
    assert_equal 'Grup Tanpa Nama', info1[:name]
    assert info1[:unnamed]
    assert_in_delta 254.0, info1[:width_mm], 0.1
    assert_in_delta 508.0, info1[:depth_mm], 0.1
    assert_in_delta 762.0, info1[:height_mm], 0.1
    refute info1[:non_uniform_scale]

    refute PulginNamer::Core::Inspector.odd_mm?(12.5)
    refute PulginNamer::Core::Inspector.odd_mm?(18.5)
    assert PulginNamer::Core::Inspector.odd_mm?(120.13)

    parent = Sketchup::Group.new(@model, name: 'Induk', pid: 104, tr: Geom::Transformation.scaling(2, 2, 2))
    child_bb = Geom::BoundingBox.new.add(Geom::Point3d.new(0, 0, 0), Geom::Point3d.new(5, 5, 5))
    child = Sketchup::Group.new(@model, name: 'Anak', pid: 105, bounds: child_bb)
    parent.entities << child
    @model.entities << parent

    items = PulginNamer::Core::Inspector.collect_hierarchy(@model)
    child_item = items.find { |i| i[:path] == '104.105' }
    refute_nil child_item
    assert_in_delta 254.0, child_item[:width_mm], 0.1
    assert_equal 1, child_item[:depth]
  end

  def test_namer_pattern_locked_and_drop_to_surface
    res_locked = PulginNamer::Core::Namer.rename_entity(@model, @locked, 'Baru')
    refute res_locked[:ok]
    assert_equal 'group_locked', res_locked[:error]

    res = PulginNamer::Core::Namer.apply_batch_rename(
      @model,
      [[@g1, Sketchup::InstancePath.new([@g1])], [@locked, Sketchup::InstancePath.new([@locked])]],
      pattern: '[Kategori]_[PxLxT]_[Urut]',
      category: 'DaunMeja',
      start_index: 1,
      digits: 2
    )
    assert res[:ok]
    assert_equal 1, res[:renamed_count]
    assert_equal 1, res[:skipped_locked_count]
    assert_equal 'DaunMeja_254x508x762_01', @g1.name

    floating_bb = Geom::BoundingBox.new.add(Geom::Point3d.new(0, 0, 0), Geom::Point3d.new(4, 4, 4))
    floater = Sketchup::Group.new(
      @model,
      name: 'Melayang',
      pid: 106,
      tr: Geom::Transformation.translation(Geom::Vector3d.new(0, 0, 10)),
      bounds: floating_bb
    )
    @model.entities << floater
    drop_res = PulginNamer::Core::Namer.drop_to_surface(@model, floater)
    assert drop_res[:ok]
    assert drop_res[:moved]
    assert_in_delta 0.0, PulginNamer::Core::Inspector.world_bounds(floater).min.z, 0.01
  end

  def test_ghost_native_unhide_resurrection_fix_and_ab_options
    PulginNamer::Core::VisibilityManager.apply_state(@model, '101', 'ghost')
    assert_equal 'ghost', PulginNamer::Core::Inspector.read_vis_state(@g1)

    # User unhides natively in SketchUp, then hides natively in SketchUp
    @g1.visible = true
    assert_equal 'solid', PulginNamer::Core::Inspector.read_vis_state(@g1)
    @g1.visible = false
    assert_equal 'hidden', PulginNamer::Core::Inspector.read_vis_state(@g1)

    # A/B options
    opt_b = Sketchup::Group.new(@model, name: 'Kaki_B', pid: 107)
    @model.entities << opt_b
    ab = PulginNamer::Core::VisibilityManager.list_ab_options(@model)
    assert_equal 1, ab.length
    sw = PulginNamer::Core::VisibilityManager.switch_ab_option(@model, ab.first[:key], 'B')
    assert sw[:ok]
    assert opt_b.visible?
    refute @g2.visible?
  end

  def test_visibility_nested_isolation_presets_and_layers
    parent = Sketchup::Group.new(@model, name: 'Kabinet', pid: 201)
    sib1 = Sketchup::Group.new(@model, name: 'Pintu', pid: 202)
    sib2 = Sketchup::Group.new(@model, name: 'Laci', pid: 203)
    parent.entities << sib1 << sib2
    @model.entities << parent

    iso = PulginNamer::Core::VisibilityManager.isolate_targets(@model, ['201.202'])
    assert iso[:ok]
    assert parent.visible?
    assert sib1.visible?
    refute sib2.visible?
    refute @g1.visible?

    rest = PulginNamer::Core::VisibilityManager.restore_isolation(@model)
    assert rest[:ok]
    assert sib2.visible?
    assert @g1.visible?

    PulginNamer::Core::VisibilityManager.save_preset(@model, 1, 'Kerja')
    ren = PulginNamer::Core::VisibilityManager.rename_preset(@model, 1, 'Fokus Pintu')
    assert ren[:ok]
    assert_equal 'Fokus Pintu', PulginNamer::Core::VisibilityManager.list_presets(@model).first[:label]
    del = PulginNamer::Core::VisibilityManager.delete_preset(@model, 1)
    assert del[:ok]
    refute PulginNamer::Core::VisibilityManager.list_presets(@model).first[:saved]

    @g1.layer.visible = false
    unhide = PulginNamer::Core::VisibilityManager.unhide_all_deep(@model, include_layers: true)
    assert unhide[:ok]
    assert @g1.layer.visible?
  end

  def test_health_scanner_and_ecosystem_queue
    e = Sketchup::Edge.new(@model)
    @model.entities << e
    report = PulginNamer::Core::HealthScanner.scan(@model)
    assert report[:ok]
    assert_equal 1, report[:summary][:loose_geometry]
    assert_equal 1, report[:summary][:unnamed_objects]
    assert_equal 1, report[:summary][:non_uniform_scaled]

    grouped = PulginNamer::Core::HealthScanner.group_loose_geometry(@model, 'Rapi_Lepas')
    assert grouped[:ok]
    assert_equal 0, PulginNamer::Core::HealthScanner.scan(@model)[:summary][:loose_geometry]

    $BIMA_SKETCHUP_MCP_REGISTRY_QUEUE = []
    PulginNamer::Core::EcosystemBridge.instance_variable_set(:@registered, false)
    assert PulginNamer::Core::EcosystemBridge.register!
    assert_equal 1, $BIMA_SKETCHUP_MCP_REGISTRY_QUEUE.length
    spec = $BIMA_SKETCHUP_MCP_REGISTRY_QUEUE.first
    assert_equal 'pulgin_namer', spec[:id]
    assert_equal 11, spec[:tools].length
  end
end
