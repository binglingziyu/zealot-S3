# frozen_string_literal: true

class PackageMigrationsController < ApplicationController
  before_action :authenticate_user!
  before_action :load_migration

  def show
    render partial: 'apps/package_migration', locals: { migration: @migration }
  end

  def create
    @migration.start!(current_user, params.require(:destination_id))
    redirect_to @app, notice: '后台迁移已提交，可以关闭窗口。', status: :see_other
  rescue ArgumentError, ActiveRecord::RecordInvalid
    redirect_to @app, alert: '无法开始迁移，请检查应用存储和安装包状态。', status: :see_other
  end

  def destroy
    @migration.cleanup!(current_user, params.require(:destination_id), params.require(:snapshot))
    redirect_to @app, notice: '旧安装包已进入删除保护期，到期后将自动清理。', status: :see_other
  rescue ArgumentError, ActiveRecord::RecordInvalid
    redirect_to @app, alert: '迁移或存储状态已变化，未安排删除。请刷新后重试。', status: :see_other
  end

  private

  def load_migration
    raise Pundit::NotAuthorizedError unless current_user.admin?
    @app = App.find(params[:app_id])
    authorize @app, :update?
    @migration = Storage::PackageMigration.new(@app)
  end
end
