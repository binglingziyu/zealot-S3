# frozen_string_literal: true

module Storage
  class PackageMigration
    attr_reader :app, :destination

    def initialize(app)
      @app = app
      @destination = app.effective_storage_profile
    rescue ArgumentError
      @destination = nil
    end

    def packages
      StoredObject.where(app: app, kind: 'package', state: 'ready',
        id: Release.where(channel_id: app.channel_ids).select(:package_object_id))
    end

    def remaining
      packages.where.not(storage_profile: destination)
    end

    def tasks
      ObjectMigration.where(app_managed: true, source_object_id: remaining.select(:id),
        target_object_id: StoredObject.where(app: app, storage_profile: destination).select(:id))
    end

    # Only include old copies directly linked to live, verified packages.
    def copies
      ObjectMigration.where(app_managed: true, state: 'complete',
        source_object_id: StoredObject.where(app: app, kind: 'package', state: 'deleted', purge_after: nil).select(:id),
        target_object_id: packages.where(storage_profile: destination).select(:id))
    end

    def snapshot
      Digest::SHA256.hexdigest([app.id, destination.id, copies.order(:id).pluck(:id)].to_json)
    end

    def start!(actor, destination_id)
      ObjectMover.authorize!(actor)
      app.with_lock do
        check_destination!(destination_id)
        remaining.order(:id).each do |source|
          task = ObjectMover.start!(source_id: source.id, target_profile_id: destination.id, actor: actor, app_managed: true)
          next unless task.state_failed?
          task.with_lock do
            next unless task.state_failed?
            task.update!(state: 'pending', user: actor, error_class: nil)
            ActiveRecord.after_all_transactions_commit { task.schedule_job }
          end
        end
      end
    end

    def cleanup!(actor, destination_id, expected)
      ObjectMover.authorize!(actor)
      app.with_lock do
        check_destination!(destination_id)
        raise ArgumentError if remaining.exists? || copies.empty? || expected != snapshot

        copies.includes(:source_object, :target_object).order(:id).each do |task|
          source = task.source_object
          target = task.target_object
          source.lock!
          target.lock!
          raise ArgumentError unless source.state_deleted? && source.purge_after.nil? && !source.retained_reference? &&
            target.state_ready? && target.retained_reference? && source.sha256.present? && source.sha256 == target.sha256

          source.update!(purge_after: StoredObject.retention_days.days.from_now)
          AuditEvent.record!(user: actor, action: 'storage.migration.cleanup', subject: task,
            details: { source_object_id: source.id, purge_after: source.purge_after })
        end
      end
    end

    private

    def check_destination!(id)
      raise ArgumentError if app.archived? || !destination || destination.id.to_s != id.to_s ||
        app.effective_storage_profile.id != destination.id
    end
  end
end
