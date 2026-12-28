# frozen_string_literal: true

class Releases::QrcodeController < ApplicationController
  include Qrcode

  skip_before_action :authenticate_tenant_user!
  before_action :set_release

  # Show the QR code for the release
  # GET /apps/:slug/(:version)/qrcode(/:size)(/:theme).(:format)
  def show
    raise Pundit::NotAuthorizedError unless helpers.logged_in_or_without_auth?(@release)

    content = friendly_channel_release_url(@release.channel, @release)
    render_qrcode(content)
  end

  private

  def set_release
    @release = Release.find params[:release_id]
    authorize @release, :show?
  end
end
