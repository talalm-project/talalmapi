class RegistrationController < ApplicationController
  def create
    cmd = Registration::Register.new(
      first_name: params[:first_name],
      last_name: params[:last_name],
      email: params[:email],
      password: params[:password],
      password_confirmation: params[:password_confirmation]
    )
    cmd.execute!

    if cmd.valid?
      render json: { token: generate_jwt(cmd.user.to_object) }
    else
      render json: cmd.payload, status: :unprocessable_content
    end
  end
end
