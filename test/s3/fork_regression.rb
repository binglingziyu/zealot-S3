# frozen_string_literal: true

# Local isolated suite. Live client tests run separately against a disposable server.
raise 'Disposable database required' unless ActiveRecord::Base.connection_db_config.configuration_hash[:host] == 'zealot-s3-test-db'
raise 'Disposable storage required' unless ENV.fetch('ZEALOT_S3_BUCKET').start_with?('zealot-test-') &&
  URI(ENV.fetch('ZEALOT_S3_ENDPOINT')).host == 'zealot-s3-test-store'
raise 'External jobs required' unless GoodJob.configuration.execution_mode == :external

%w[foundation management_api management_ui private_routes app_creation_access service_accounts
   legacy_parse_access public_share webhook_access debug_file_empty_state web_hook_delivery
   remote_backup concurrent_storage reconciliation object_migration local_download
   parser_isolation public_download ipa_validation].each { |name| require_relative name }

# Several suites subclass MultipartTest for fixtures. Execute each inherited test
# only once, in its original class, and keep the server-dependent cases separate.
module ForkRegressionCases
  def runnable_methods
    super.select { |name| instance_method(name).owner == self && !name.start_with?('test_live_ruby_client_') }
  end
end

[MultipartTest, FoundationTest].each { |base| base.singleton_class.prepend(ForkRegressionCases) }
