class ApplicationController < ActionController::API
  include ApiHelpers
  wrap_parameters false
  rescue_from Aws::S3::Errors::ServiceError, Seahorse::Client::NetworkingError do
    render json: { message: "Storage request failed." }, status: 502
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { message: "not found" }, status: 404
  end
  rescue_from ActiveRecord::RecordInvalid do |exception|
    render json: exception.record.errors.to_hash, status: 422
  end
  rescue_from ActiveRecord::RecordNotUnique do
    render json: { message: "already taken" }, status: 422
  end
  rescue_from ApiError do |exception|
    render json: exception.payload, status: exception.status
  end

  def input
    request.request_parameters.deep_stringify_keys
  end

  def reject_selection!
    if input.keys.intersect?(%w[model model_id connector_id])
      ApiError.invalid(:model_settings, "Model selection moved to global Settings.")
    end
  end


  def authenticate_user!
    unless request.headers["Authorization"].to_s.match?(/\ABearer \S+\z/i)
      render json: { message: "authentication required" }, status: :unauthorized
      return
    end

    jwt_token = request.headers["Authorization"].split(" ")[1]
    payload = decode_jwt(jwt_token)[0]

    @current_user = User.find_by_id(payload["id"])

    if @current_user.blank? || @current_user.deleted?
      render json: { message: "invalid authorization" }, status: :unauthorized
    end
  rescue JWT::DecodeError, JWT::ExpiredSignature
    render json: { message: "invalid authorization" }, status: :unauthorized
  end
end
