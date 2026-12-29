# frozen_string_literal: true

require 'zip'

# Some repackers copy the central UX timestamps into the local header.
# Preserve its actual size when rubyzip calculates the compressed data offset.
if Gem.loaded_specs.fetch('rubyzip').version.to_s == '3.7.0'
  module ZealotS3::OldUnixTimestamps
    def merge(binstr)
      @timestamps_only = binstr.bytesize == 12 && binstr.start_with?("UX\x08\x00".b)
      super
    end

    def pack_for_local
      return pack_for_c_dir if @timestamps_only && uid.nil? && gid.nil?

      super
    end
  end

  Zip::ExtraField::OldUnix.prepend(ZealotS3::OldUnixTimestamps)
end
