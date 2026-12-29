# frozen_string_literal: true

require 'zip'
require 'zlib'

module Uploads
  class IpaVerifier
    class Rejected < StandardError; end

    METADATA = 'IPA 包含 macOS 元数据（._ 文件、.DS_Store 或 __MACOSX），请用 Xcode 重新导出或关闭元数据后重新打包上传。'
    INVALID = 'IPA 缺少签名资源清单，请检查是否已签名并重新导出。'
    CORRUPT = 'IPA 文件校验失败，请重新导出后上传。'
    MALFORMED = 'IPA 结构异常，必须包含一个完整的 Payload/*.app。请重新导出后上传。'

    def self.rejected?(message)
      [METADATA, INVALID, MALFORMED, CORRUPT].include?(message)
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

        manifest = zip.find_entry(roots.first + '_CodeSignature/CodeResources')
        raise Rejected, INVALID unless manifest&.file? && manifest.size.positive?

        entries.each do |entry|
          next if entry.directory?
          raise Rejected, MALFORMED unless entry.file? && !entry.name.include?('\\')

          remaining = entry.size
          crc = 0
          entry.get_input_stream do |stream|
            while (chunk = stream.read(128 * 1024))
              remaining -= chunk.bytesize
              raise Rejected, CORRUPT if remaining.negative?
              crc = Zlib.crc32(chunk, crc)
            end
          end
          raise Rejected, CORRUPT unless remaining.zero? && crc == entry.crc
        end
      end
      true
    rescue Zip::Error, Zlib::Error, EOFError
      raise Rejected, MALFORMED
    end
  end
end
