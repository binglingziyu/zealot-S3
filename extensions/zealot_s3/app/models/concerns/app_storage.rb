# frozen_string_literal: true

module AppStorage
  extend ActiveSupport::Concern

  included do
    belongs_to :group, optional: true
    belongs_to :storage_profile, optional: true
    has_many :storage_grants, dependent: :destroy
  end

  def effective_storage_profile
    selected = storage_profile || group&.storage_profile || StorageProfile.find_by(system_default: true)
    raise ArgumentError, 'No enabled storage is configured' unless selected&.enabled?

    selected
  end

  def invalidate_access!
    self.class.where(id: id).update_all('access_version = access_version + 1')
  end
end
