# frozen_string_literal: true

require_relative 'routes'
require_relative '../zealot/database_archive'

module ZealotS3
  # Keep host model names, URL helpers and serialized job names stable.
  class Engine < Rails::Engine
    config.root = File.expand_path('../..', __dir__)

    unless config.root.join('compat/assembled').file?
      raise 'Build Dockerfile.s3 or assemble a separate tree first. See extensions/zealot_s3/README.md'
    end

    initializer 'zealot_s3.replacements', before: :setup_main_autoloader do |app|
      # Only these reviewed replacements may shadow a host class.
      File.foreach(root.join('compat/replacements.sha256')) do |line|
        path = line.split.fetch(1)
        raise "Missing extension replacement for #{path}" unless root.join(path).file?

        Rails.autoloaders.main.ignore(app.root.join(path))
      end
    end
  end
end
