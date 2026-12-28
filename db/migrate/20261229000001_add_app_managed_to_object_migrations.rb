# frozen_string_literal: true

class AddAppManagedToObjectMigrations < ActiveRecord::Migration[8.1]
  def change
    add_column :object_migrations, :app_managed, :boolean, null: false, default: false
  end
end
