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
    { '._Info.plist' => 'macOS', '_CodeSignature/CodeResources' => '缺少签名资源清单' }.each do |filename, message|
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'sample.ipa')
        FileUtils.cp(File.join(__dir__, 'fixtures/iphone.ipa'), path)
        Zip::File.open(path) do |zip|
          name = "Payload/AppInfoDemo.app/#{filename}"
          if filename.start_with?('._')
            zip.get_output_stream(name) { |io| io.write('test') }
          else
            zip.remove(name)
          end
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
        assert_equal 'ipa_check', upload.processing_stage
        assert_includes upload.error_message, message
        assert_nil upload.release_id
        assert_empty @channel.releases.reload
      end
    end
  end

  def test_ipa_in_linux_container
    assert Uploads::IpaVerifier.new.verify!(File.join(__dir__, 'fixtures/iphone.ipa'))
  end

  def test_corrupt_payload
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'corrupt.ipa')
      Zip::File.open(path, create: true) do |zip|
        %w[Info.plist _CodeSignature/CodeResources].each do |name|
          zip.get_output_stream("Payload/Test.app/#{name}", compression_method: Zip::Entry::STORED) { |io| io.write('sample-data') }
        end
      end
      File.binwrite(path, File.binread(path).sub('sample-data', 'broken-data'))
      error = assert_raises(Uploads::IpaVerifier::Rejected) { Uploads::IpaVerifier.new.verify!(path) }
      assert_equal Uploads::IpaVerifier::CORRUPT, error.message
    end
  end
end
