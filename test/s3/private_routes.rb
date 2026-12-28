require 'minitest/autorun'
require 'tmpdir'
require 'zip'
raise 'Disposable bucket required' unless ENV.fetch('ZEALOT_S3_BUCKET').start_with?('zealot-test-')

class PrivateRoutesTest < Minitest::Test
  def setup
    @tag = SecureRandom.hex(6)
    @owner = User.find_by!(email: ENV.fetch('ZEALOT_ADMIN_EMAIL'))
    @owner_pat, @owner_token = PersonalAccessToken.issue!(user: @owner, name: @tag, scopes: %w[api:read api:write])
    @outsider = User.create!(username: "outsider-#{@tag}", email: "outsider-#{@tag}@test.invalid", password: SecureRandom.hex(20), confirmed_at: Time.current)
    @grant = App.create!(name: "API grant #{@tag}")
    Collaborator.create!(user: @outsider, app: @grant, role: 'developer')
    _, @api_token = PersonalAccessToken.issue!(user: @outsider, name: 'Test', scopes: %w[api:read api:write])
    @profile = StorageProfile.create!(
      name: "Private store #{@tag}", provider: 'minio', region: ENV.fetch('ZEALOT_S3_REGION'),
      bucket: ENV.fetch('ZEALOT_S3_BUCKET'), endpoint: ENV.fetch('ZEALOT_S3_ENDPOINT'),
      force_path_style: true, prefix: "share-#{@tag}"
    )
    @profile.credentials = {
      access_key_id: ENV.fetch('ZEALOT_S3_ACCESS_KEY_ID'),
      secret_access_key: ENV.fetch('ZEALOT_S3_SECRET_ACCESS_KEY')
    }
    @profile.save!
    @group = Group.create!(name: "Private #{@tag}")
    @app = App.create!(name: "Private app #{@tag}", group: @group, storage_profile: @profile)
    @app.create_owner(@owner)
    @channel = @app.schemes.create!(name: 'Private').channels.create!(name: 'Linux', device_type: 'linux', bundle_id: '*')
    @session = ActionDispatch::Integration::Session.new(Rails.application)
    @session.host!(ENV.fetch('ZEALOT_DOMAIN'))
    @session.https!
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'test.zip')
      Zip::File.open(path, create: true) { |z| z.get_output_stream('readme') { |f| f.write('private package') } }
      @session.post('/api/apps/upload', params: { token: @owner_token, channel_key: @channel.key, file: Rack::Test::UploadedFile.new(path) })
      assert_equal 201, @session.response.status
      @release = @channel.releases.first!
    end
  end

  def teardown
    @owner_pat.destroy!
    @grant.destroy!
    if @app
      objects = StoredObject.where(app: @app).to_a
      objects.each do |object|
        @profile.client.delete_object(bucket: @profile.bucket, key: object.key)
      end
      UploadSession.where(app: @app).delete_all
      StoredObject.where(id: objects.map(&:id)).update_all(app_id: nil)
    end
    @app&.destroy!
    StoredObject.where(id: objects.map(&:id)).delete_all if objects
    @group&.destroy!
    @profile&.destroy!
    @outsider&.destroy!
  end

  def test_api_list_and_guessable_resources_are_private
    @session.get('/api/apps', params: { token: @api_token })
    assert_equal 200, @session.response.status
    refute_includes @session.response.body, @app.name
    @session.get("/api/apps/#{@app.id}", params: { token: @api_token })
    assert_equal 403, @session.response.status
    @session.get("/api/channels/#{@channel.id}", params: { token: @api_token })
    assert_equal 403, @session.response.status
    @session.get(@release.download_url)
    refute_includes @session.response.headers['Location'].to_s, 'X-Amz-Signature'
    @session.get("/download/releases/#{@release.id}/#{@release.download_filename}")
    refute_includes @session.response.headers['Location'].to_s, 'X-Amz-Signature'
    GroupMembership.create!(user: @outsider, group: @group, role: 'viewer')
    @session.get('/api/apps', params: { token: @api_token })
    assert_equal 200, @session.response.status
    assert_includes @session.response.body, @app.name
    @session.get("/api/apps/#{@app.id}", params: { token: @api_token })
    assert_equal 200, @session.response.status
  end

  def test_group_viewer_cannot_upload_or_manage
    membership = GroupMembership.create!(user: @outsider, group: @group, role: 'viewer')
    refute ReleasePolicy.new(@outsider, @release).create?
    refute ChannelPolicy.new(@outsider, @channel).update?
    membership.update!(role: 'developer')
    assert ReleasePolicy.new(@outsider, @release).create?
    refute ChannelPolicy.new(@outsider, @channel).update?
    membership.update!(role: 'admin')
    assert ChannelPolicy.new(@outsider, @channel).update?
  end
end
