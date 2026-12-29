# frozen_string_literal: true

# Reproduce the old schema transition only in an empty, disposable fixture DB.
config = ActiveRecord::Base.connection_db_config
raise 'Disposable test database required' unless config.database == 'fork_legacy_links' &&
  config.configuration_hash[:host] == 'zealot-s3-test-db' && ENV.fetch('ZEALOT_S3_BUCKET').start_with?('zealot-test-')
raise 'Use a fresh database' if App.unscoped.exists? || Channel.unscoped.exists? || PublicLink.exists?

require Dir[Rails.root.join('db/migrate/20261027000000*.rb')].fetch(0)
ApplicationRecord.transaction do
  app = App.create!(name: 'Legacy upload')
  app.schemes.create!(name: 'Legacy scheme').channels.create!(
    name: 'Legacy Android', device_type: 'android', share_mode: 'public', bundle_id: '*'
  )
  AddPublicInstallLinks.migrate(:down)
  AddPublicInstallLinks.migrate(:up)
end
