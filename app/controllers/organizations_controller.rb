# frozen_string_literal: true

class OrganizationsController < ApplicationController
  # Old menu links and bookmarks should reach the fork's group manager.
  def new
    redirect_to groups_path
  end

  # Never reinterpret an organization submission as a group creation.
  def create
    redirect_to groups_path, status: :see_other
  end
end
