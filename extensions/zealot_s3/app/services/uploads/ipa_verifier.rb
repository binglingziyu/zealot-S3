# frozen_string_literal: true

require 'zip'
require 'tmpdir'

module Uploads
  class IpaVerifier
    class Rejected < StandardError; end
    class Unavailable < StandardError; end

    METADATA = 'IPA 包含 macOS 元数据（._ 文件、.DS_Store 或 __MACOSX），请用 Xcode 重新导出或关闭元数据后重新打包上传。'
    INVALID = 'IPA 签名验证失败，请检查签名证书、应用资源和内嵌框架，重新导出后上传。'
    OFFLINE = 'IPA 签名校验服务暂不可用，未发布。请联系管理员恢复服务后重试。'
    MALFORMED = 'IPA 结构异常，必须包含一个完整的 Payload/*.app。请重新导出后上传。'

    def self.rejected?(message)
      [METADATA, INVALID, MALFORMED].include?(message)
    end

    def self.check!(path, filename:, channel:, parser:)
      return unless File.extname(filename.to_s).casecmp?('.ipa') || channel.ios? ||
        (parser.respond_to?(:platform) && parser.platform == AppInfo::Platform::IOS)

      yield if block_given?
      new.verify!(path)
    end

    def verify!(path)
      ArchiveGuard.check!(path)
      Zip::File.open(path) do |zip|
        entries = zip.select { |entry| entry.name.start_with?('Payload/') }
        if entries.any? { |entry| entry.name.split('/').any? { |name| name.start_with?('._') || %w[.DS_Store __MACOSX].include?(name) } } ||
            zip.any? { |entry| entry.name.start_with?('__MACOSX/Payload/') }
          raise Rejected, METADATA
        end
        roots = entries.filter_map { |entry| entry.name[%r{\APayload/[^/]+\.app/}] }.uniq
        raise Rejected, MALFORMED unless roots.one? && zip.find_entry(roots.first + 'Info.plist')

        root = ENV['ZEALOT_IPA_QUEUE']
        raise Unavailable, OFFLINE unless root.present? && File.directory?(root)
        # Only the bundle is staged. No credentials, upload tickets or executable commands cross the mount.
        Dir.mktmpdir('ipa-', root) do |dir|
          entries.each do |entry|
            next unless entry.name.start_with?(roots.first) && !entry.directory?
            relative = entry.name.delete_prefix(roots.first)
            raise Rejected, MALFORMED if relative.include?('\\') || relative.split('/').any? { |part| part.empty? || part == '.' || part == '..' }
            extract(entry, File.join(dir, 'Bundle.app', relative))
          end
          File.write(File.join(dir, 'ready'), '')
          wait_for_result(dir)
        end
      end
    rescue Zip::Error, Errno::EEXIST, Errno::ENOTDIR
      raise Rejected, MALFORMED
    rescue SystemCallError
      raise Unavailable, OFFLINE
    end

    private

    def extract(entry, path)
      raise Rejected, MALFORMED unless entry.file?
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |output|
        output.binmode
        entry.get_input_stream do |stream|
          remaining = entry.size
          while (chunk = stream.read(128 * 1024))
            remaining -= chunk.bytesize
            raise Rejected, MALFORMED if remaining.negative?
            output.write(chunk)
          end
          raise Rejected, MALFORMED unless remaining.zero?
        end
      end
    end

    def wait_for_result(dir)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 75
      loop do
        %w[valid invalid unavailable].each do |result|
          next unless File.file?(File.join(dir, result))
          return true if result == 'valid'
          raise Rejected, INVALID if result == 'invalid'
          raise Unavailable, OFFLINE
        end
        raise Unavailable, OFFLINE if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.2
      end
    end
  end
end
