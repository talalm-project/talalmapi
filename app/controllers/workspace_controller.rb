class WorkspaceController < AuthenticatedController
  skip_before_action :authenticate_user!, :authorize_active!, only: :upload
  before_action :authorize_admin!, only: :doctor

  def doctor
    render json: System::Doctor.new.execute!
  end

  def dashboard
    render json: Dashboard::Show.new(@current_user).execute!
  end

  def upload
    file = Upload.new(params[:file], filename: params[:filename])
    render json: { file: file.store! }, status: :created
  end
end
