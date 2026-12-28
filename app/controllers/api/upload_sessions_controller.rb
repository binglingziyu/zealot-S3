# frozen_string_literal: true
class Api::UploadSessionsController < Api::BaseController
  include UploadSessionActions
  # The shared actions check ownership and upload permissions for each request.
  skip_after_action :verify_authorized
  before_action :validate_user_token
  before_action :set_upload, except: :create
  rescue_from ArgumentError, with: :invalid_upload
end
