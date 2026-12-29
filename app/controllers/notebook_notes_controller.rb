class NotebookNotesController < AuthenticatedController
  before_action :load_book

  def index
    render json: { records: @book.notebook_notes.order(created_at: :desc).map(&:to_h) }
  end

  def create
    render json: @notes.create(input).to_h, status: :created
  end

  def toggle_context
    render json: @notes.toggle(params[:id]).to_h
  end

  def destroy
    @notes.destroy(params[:id])
    render json: { message: "ok" }
  end

  private

  def load_book
    scope = @current_user.admin? && action_name != "create" ? Notebook.all : Notebook.where(user: @current_user)
    @book = scope.find(params[:notebook_id])
    @notes = Notebooks::Notes.new(@book)
  end
end
