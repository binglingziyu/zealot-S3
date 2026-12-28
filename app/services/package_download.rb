# frozen_string_literal: true

class PackageDownload
  # Only called after channel or installation access has been granted.
  def self.url(release, routes)
    object = release.package_object
    url = release.file.signed_download_url(filename: release.download_filename)
    return url unless object && URI(url).host&.end_with?('.aliyuncs.com')

    ttl = [object.storage_profile.url_expires_in, 3600].min
    ticket = release.signed_id(purpose: purpose(object.id), expires_in: ttl.seconds)
    routes.package_stream_url(object.id, ticket: ticket)
  end

  def self.purpose(id)
    "package-stream-#{id}"
  end
end
