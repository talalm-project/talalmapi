class PaperFilesController < AuthenticatedController
  before_action :load_project

  def index
    render json: { records: @paper.paper_files.order(created_at: :desc) }
  end

  def upload
    render json: @project.upload(Upload.new(params[:file]), params[:path]), status: :created
  end

  def show
    render json: file
  end

  def content
    render json: @project.content(file)
  end

  def update_content
    render json: @project.update(file, input)
  end

  def destroy
    @project.remove([file])
    render json: { deleted: true }
  end

  def destroy_folder
    render json: @project.destroy_folder(params[:path])
  end

  private

  def file
    @paper.paper_files.find(params[:id])
  end

  def load_project
    @paper = Paper.where(user: @current_user).find(params[:paper_id])
    @project = Papers::Project.new(@paper)
  end
end
