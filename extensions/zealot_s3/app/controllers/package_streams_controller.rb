# frozen_string_literal: true

class PackageStreamsController < ActionController::API
  def show
    id = params[:stored_id]
    release = Release.find_signed(params[:ticket].to_s, purpose: PackageDownload.purpose(id))
    return head :forbidden unless release

    object = release.package_object
    return head :not_found unless object&.id.to_s == id && object.state_ready? && object.kind == 'package'

    size = object.byte_size
    range = request.get_header('HTTP_RANGE')
    if range
      ranges = Rack::Utils.get_byte_ranges(range, size)
      unless ranges&.one?
        headers['Content-Range'] = "bytes */#{size}"
        return head :range_not_satisfiable
      end
      part = ranges.first
      headers['Content-Range'] = "bytes #{part.first}-#{part.last}/#{size}"
      self.status = :partial_content
    end

    profile = object.storage_profile
    client = profile.client
    options = { bucket: profile.bucket, key: object.key }
    options[:range] = "bytes=#{part.first}-#{part.last}" if part
    headers['Accept-Ranges'] = 'bytes'
    headers['Content-Length'] = (part ? part.size : size).to_s
    headers['Content-Disposition'] = ActionDispatch::Http::ContentDisposition.format(
      disposition: 'attachment', filename: release.download_filename
    )
    headers['Cache-Control'] = 'private, no-store'
    headers['Last-Modified'] = object.updated_at.httpdate
    headers['X-Accel-Buffering'] = 'no'
    self.content_type = object.filename.to_s.downcase.end_with?('.apk') ? 'application/vnd.android.package-archive' : 'application/octet-stream'
    self.response_body = Enumerator.new do |body|
      client.get_object(options) { |chunk| body << chunk } unless request.head?
    end
  end
end
