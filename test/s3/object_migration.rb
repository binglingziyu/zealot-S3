require_relative 'multipart'

class ObjectMigrationTest < MultipartTest
  def teardown
    ObjectMigration.where(source_object_id: @profile.stored_objects.select(:id)).delete_all
    super
  end

  def test_migration_recovers_after_copy_and_switches_all_artifact_kinds
    target = @profile.dup
    target.name = "Migration target #{@tag}"
    target.bucket = "zealot-test-migration-#{@tag}"
    target.save!
    @extra_profiles << target
    target.client.create_bucket(bucket: target.bucket)
    sources = %w[package icon debug].to_h do |kind|
      bytes = "#{kind} bytes #{@tag}"
      key = @profile.key("objects/#{SecureRandom.uuid}.bin")
      @profile.client.put_object(bucket: @profile.bucket, key: key, body: bytes)
      object = StoredObject.create!(storage_profile: @profile, app: @app, key: key, filename: "#{kind}.bin",
        kind: kind, state: 'ready', byte_size: bytes.bytesize, sha256: Digest::SHA256.hexdigest(bytes))
      [kind, object]
    end
    release = @channel.releases.new(package_object: sources['package'], icon_object: sources['icon'])
    release[:file] = 'package.bin'
    release[:icon] = 'icon.bin'
    release.save!(validate: false)
    DebugFile.insert_all!([{ app_id: @app.id, file: 'debug.bin', stored_object_id: sources['debug'].id,
      device_type: 'ios', checksum: SecureRandom.hex(16), created_at: Time.current, updated_at: Time.current }])
    debug = DebugFile.find_by!(app: @app)

    sources.each do |kind, source|
      migration = Storage::ObjectMover.start!(source_id: source.id, target_profile_id: target.id, actor: @user)
      interrupted = Storage::ObjectMover.new(migration)
      interrupted.define_singleton_method(:switch_references!) { |*| raise IOError, 'Simulated interruption after verified copy' }
      assert_raises(IOError) { interrupted.run }
      assert_equal 'failed', migration.reload.state
      assert_equal 'ready', source.reload.state
      current = kind == 'debug' ? debug.reload.stored_object_id : release.reload.public_send("#{kind}_object_id")
      assert_equal source.id, current

      Storage::ObjectMover.run(migration.id)
      assert_equal 'complete', migration.reload.state
      current = kind == 'debug' ? debug.reload.stored_object_id : release.reload.public_send("#{kind}_object_id")
      assert_equal migration.target_object_id, current
      migrated = migration.target_object.reload
      received = target.client.get_object(bucket: target.bucket, key: migrated.key).body.read
      assert_equal source.sha256, Digest::SHA256.hexdigest(received)
      assert_equal 'deleted', source.reload.state
      assert_operator source.purge_after, :>, 36.days.from_now
      assert_equal source.sha256, Digest::SHA256.hexdigest(@profile.client.get_object(bucket: @profile.bucket, key: source.key).body.read)
      assert_equal migration.id, Storage::ObjectMover.start!(source_id: source.id, target_profile_id: target.id, actor: @user).id
    end
    assert_equal @profile.id, @app.reload.effective_storage_profile.id
  end

  def test_app_package_migration_and_cleanup
    target = @profile.dup
    target.update!(name: "Packages #{@tag}", bucket: "zealot-test-packages-#{@tag}")
    @extra_profiles << target
    target.client.create_bucket(bucket: target.bucket)
    bytes = "Package #{@tag}"
    source = @profile.stored_objects.create!(app: @app, kind: 'package', state: 'ready',
      key: @profile.key("objects/#{SecureRandom.uuid}.apk"), filename: 'sample.apk',
      byte_size: bytes.bytesize, sha256: Digest::SHA256.hexdigest(bytes))
    @profile.client.put_object(bucket: @profile.bucket, key: source.key, body: bytes)
    release = @channel.releases.new(package_object: source)
    release[:file] = source.filename
    release.save!(validate: false)
    Warden.test_mode!
    login_as(@user, scope: :user)
    client = ActionDispatch::Integration::Session.new(Rails.application)
    client.host! ENV.fetch('ZEALOT_DOMAIN')
    client.https!
    path = "/apps/#{@app.id}"
    endpoint = "#{path}/package_migration"
    client.get(path)
    assert_equal 200, client.response.status
    refute_includes client.response.body, '迁移安装包'
    @app.update!(storage_profile: target)
    client.get(path)
    assert_equal 200, client.response.status
    assert_includes client.response.body, '迁移安装包'
    token = Nokogiri::HTML(client.response.body).at_css('meta[name="csrf-token"]')['content']
    headers = { 'X-CSRF-Token' => token }
    values = { destination_id: target.id }
    2.times do
      client.post(endpoint, params: values, headers: headers)
      assert_equal 303, client.response.status
    end
    task = ObjectMigration.where(source_object: source).sole
    client.get(endpoint, headers: { 'Turbo-Frame' => 'package_migration' })
    assert_equal 200, client.response.status
    assert_includes client.response.body, '后台迁移中'
    @profile.client.put_object(bucket: @profile.bucket, key: source.key, body: bytes.reverse)
    assert_raises(IOError) { Storage::ObjectMover.run(task.id) }
    assert_equal source.id, release.reload.package_object_id
    client.get(path)
    assert_includes client.response.body, '重试安装包迁移'
    @profile.client.put_object(bucket: @profile.bucket, key: source.key, body: bytes)
    client.post(endpoint, params: values, headers: headers)
    assert_equal 'pending', task.reload.state
    ObjectMigrationJob.perform_now(task.id)
    assert_equal 'complete', task.reload.state
    assert_equal task.target_object_id, release.reload.package_object_id
    assert_nil source.reload.purge_after
    client.get(path)
    assert_equal 200, client.response.status
    assert_includes client.response.body, '是否删除旧桶文件'
    snapshot = Nokogiri::HTML(client.response.body).at_css('input[name="snapshot"]')['value']
    client.delete(endpoint, params: values.merge(snapshot: 'stale'), headers: headers)
    assert_nil source.reload.purge_after
    client.delete(endpoint, params: values.merge(snapshot: snapshot), headers: headers)
    assert_equal 303, client.response.status
    assert_operator source.reload.purge_after, :>, 36.days.from_now
    assert_equal 'ready', task.target_object.reload.state
    client.get(path)
    refute_includes client.response.body, '是否删除旧桶文件'
    source.update!(purge_after: 1.minute.ago)
    PurgeStoredObjectsJob.perform_now
    assert source.reload.state_purged?
    assert_equal bytes, target.client.get_object(bucket: target.bucket, key: task.target_object.key).body.read
  end
end
