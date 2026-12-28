# frozen_string_literal: true

class DebugFileTeardownJob < ApplicationJob
  queue_as :app_parse

  def perform(debug_file_id, user_id = nil, strict: false)
    debug_file = debug_file_id.is_a?(DebugFile) ? debug_file_id : DebugFile.find_by(id: debug_file_id)
    return unless debug_file

    if user_id && !Access::AppAccess.allowed?(User.find_by(id: user_id), debug_file.app, action: :upload)
      raise Pundit::NotAuthorizedError
    end
    service = DebugFileTeardownService.new(debug_file)
    if service.call(strict: strict)
      return if strict
      notificate_success(
        user_id: user_id,
        type: 'teardown',
        refresh_page: true,
        message: t('active_job.debug_file.success', id: debug_file.id)
      )
    else
      raise service.error_message.to_s if strict
      notificate_failure(
        user_id: user_id,
        type: 'teardown',
        message: service.error_message
      )
    end

    broadcast_row(debug_file)
  end

  private

  def broadcast_row(debug_file)
    app = debug_file.app

    Turbo::StreamsChannel.broadcast_replace_to(
      [app, :debug_files],
      target: dom_id(debug_file),
      partial: 'debug_files/debug_file',
      locals: { debug_file: debug_file, app: app }
    )
  end
end
