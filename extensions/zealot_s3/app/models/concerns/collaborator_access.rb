# frozen_string_literal: true

module CollaboratorAccess
  extend ActiveSupport::Concern

  included do
    after_save :invalidate_app_access
    after_destroy :invalidate_app_access
  end

  private

  def invalidate_app_access
    App.where(id: [app_id, app_id_before_last_save].compact).update_all('access_version = access_version + 1')
  end
end
