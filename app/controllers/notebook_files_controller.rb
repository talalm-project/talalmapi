class NotebookFilesController < AuthenticatedController
  before_action :load_book

  def index
    render json: { records: @book.notebook_files.order(created_at: :desc).map(&:to_h) }
  end

  def create
    record = Notebooks::Files.new(@book).create(params[:name], params[:file])
    render json: record.to_h, status: :created
  end

  def download
    file = @book.notebook_files.find(params[:id])
    send_data Storage.read(file.object_key), filename: file.filename, type: file.content_type
  end

  def destroy
    Notebooks::Files.new(@book).destroy(@book.notebook_files.find(params[:id]))
    render json: { message: "ok" }
  end

  private

  def load_book
    @book = (@current_user.admin? ? Notebook.all : Notebook.where(user: @current_user)).find(params[:notebook_id])
  end
end
