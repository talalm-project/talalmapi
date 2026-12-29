class NotebooksController < AuthenticatedController
  before_action :reject_selection!, only: %i[create update infer]
  before_action :load_notebook, except: %i[index create]

  def index
    books = Notebook.where(user: @current_user).includes(:notebook_files).order(created_at: :desc)
    books = books.where("title ILIKE :q OR status ILIKE :q", q: "%#{params[:query]}%") if params[:query].present?
    books = books.where("title ILIKE ?", "%#{params[:title]}%") if params[:title].present?
    books = books.where(status: params[:status]) if params[:status].present?
    page = books.page(params[:page]).per(15)
    settings = ModelSetting.current.payload
    render json: { records: page.map { |book| book.to_h(settings) }, total_pages: [page.total_pages, 1].max,
      current_page: page.current_page, next_page: page.next_page, prev_page: page.prev_page }
  end

  def show
    render json: @book.to_h
  end

  def create
    render json: Notebooks::Save.new(@current_user, input).execute!.to_h, status: :created
  end

  def update
    render json: Notebooks::Save.new(@current_user, input, @book).execute!.to_h
  end

  def destroy
    Notebooks::Files.new(@book).destroy
    render json: { message: "ok" }
  end

  def reindex
    render json: Notebooks::Files.new(@book).reindex
  end

  def infer
    render json: Notebooks::Infer.new(@book, input).execute!
  end

  private

  def load_notebook
    scope = @current_user.admin? && !%w[show update].include?(action_name) ? Notebook.all : Notebook.where(user: @current_user)
    @book = scope.find(params[:id])
  end
end
