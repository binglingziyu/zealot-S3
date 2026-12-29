# frozen_string_literal: true
require_relative 'multipart'
require 'zip'

class IpaValidationTest < MultipartTest
  def test_old_unix_header_preserves_exact_length
    [[1, 2].pack('VV'), [1, 2, 3, 4].pack('VVvv')].each do |data|
      header = 'UX'.b + [data.bytesize].pack('v') + data
      assert_equal header, Zip::ExtraField::OldUnix.new(header).to_local_bin
    end
  end

  def test_ipa_rejections_prevent_api_and_direct_publication
    @channel.update!(device_type: 'ios', bundle_id: '*')
    { '._Info.plist' => 'macOS', 'unsigned-file.txt' => '签名验证失败' }.each do |filename, message|
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'sample.ipa')
        FileUtils.cp(File.join(__dir__, 'fixtures/iphone.ipa'), path)
        Zip::File.open(path) do |zip|
          zip.get_output_stream("Payload/AppInfoDemo.app/#{filename}") { |io| io.write('test') }
        end
        client = ActionDispatch::Integration::Session.new(Rails.application)
        client.host! ENV.fetch('ZEALOT_DOMAIN')
        client.https!
        client.post('/api/apps/upload', params: {
          token: @test_token, channel_key: @channel.key, file: Rack::Test::UploadedFile.new(path, 'application/octet-stream')
        })
        assert_equal 422, client.response.status
        assert_includes client.response.body, message

        data = File.binread(path)
        upload = Uploads::Multipart.initiate(user: @user, channel: @channel, filename: 'sample.ipa',
          byte_size: data.bytesize, sha256: Digest::SHA256.hexdigest(data), idempotency_key: SecureRandom.hex(12))
        transfer = Uploads::Multipart.new(upload, actor: @user)
        assert_equal '200', put(transfer.sign_parts([1]).first, data).code
        transfer.complete
        assert_equal 'queued', upload.reload.processing_stage
        ProcessUploadJob.perform_now(upload.id)
        assert_equal 'failed', upload.reload.state
        assert_equal 'signing', upload.processing_stage
        assert_includes upload.error_message, message
        assert_nil upload.release_id
        assert_empty @channel.releases.reload
      end
    end
  end

  def test_ipa_missing_verifier_does_not_publish
    previous = ENV.delete('ZEALOT_IPA_QUEUE')
    assert_raises(Uploads::IpaVerifier::Unavailable) do
      Uploads::IpaVerifier.new.verify!(File.join(__dir__, 'fixtures/iphone.ipa'))
    end
  ensure
    ENV['ZEALOT_IPA_QUEUE'] = previous
  end
end
