# frozen_string_literal: true

class WebHookService
  EVENT_MAPPING = {
    upload: 'upload_events',
    upload_events: 'upload_events',
    download: 'download_events',
    download_events: 'download_events',
    changelog: 'changelog_events',
    changelog_events: 'changelog_events'
  }.freeze

  def self.call(...)
    new(...).call
  end

  def initialize(event, channel:, release: nil, user: nil)
    @event_column = normalize_event(event)
    @channel = channel
    @release = release || channel.releases.last
    @user = user
  end

  def call
    return unless @release
    @channel.perform_web_hook(@event_column, @user&.id, release: @release)
  end

  private

  def normalize_event(event)
    EVENT_MAPPING[event.to_sym] || event.to_s
  end
end
