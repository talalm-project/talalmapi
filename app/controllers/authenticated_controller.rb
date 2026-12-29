class AuthenticatedController < ApplicationController
  include ApiHelpers

  before_action :authenticate_user!
  before_action :authorize_active!

  def authorize_active!
    if not @current_user.present?
      render json: { message: "unauthorized" }, status: :unauthorized
    elsif !@current_user.active?
      render json: { message: "forbidden" }, status: :forbidden
    end
  end

  def authorize_admin!
    if not @current_user.admin?
      render json: { message: "invalid authorization" }, status: :forbidden
    end
  end
end
