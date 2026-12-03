# SketchUp Extension Entry Point
require 'sketchup.rb'
require 'extensions.rb'

# Namespace module for the SketchUp Group Namer, Hover HUD, and Eye Visibility extension.
module PulginNamer
  PLUGIN_ID = 'pulgin_namer'.freeze
  PLUGIN_NAME = 'Pulgin Namer & HUD'.freeze
  PLUGIN_VERSION = '0.3.0'.freeze

  unless file_loaded?(__FILE__)
    loader_path = File.join(File.dirname(__FILE__), 'pulgin_namer', 'main.rb')
    extension = SketchupExtension.new(PLUGIN_NAME, loader_path)
    extension.description = 'Fast group naming, real-time viewport hover dimension HUD, and 3-stage Eye visibility control.'
    extension.version = PLUGIN_VERSION
    extension.creator = 'shint'
    Sketchup.register_extension(extension, true)
    file_loaded(__FILE__)
  end
end
