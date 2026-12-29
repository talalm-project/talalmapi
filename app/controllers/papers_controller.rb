class PapersController < AuthenticatedController
  before_action :load_paper, except: %i[index create]
  before_action :reject_selection!, only: :latex_support_inference

  def index
    render json: { records: Paper.where(user: @current_user).order(created_at: :desc).map(&:to_h) }
  end

  def create
    render json: Papers::Project.create(@current_user, params[:name]).to_h, status: :created
  end

  def show
    render json: @paper.to_h
  end

  def compile
    render json: Papers::Compile.enqueue(@paper), status: :created
  end

  def latest_pdf
    job = @paper.compile_jobs.find(@paper.data["latest_compile_job_id"])
    send_data Storage.read(job.output_pdf_key), type: "application/pdf", filename: "output.pdf"
  end

  def latex_support_inference
    render json: Papers::Assistant.new(@paper, input).execute!
  end

  def destroy
    Papers::Project.new(@paper).destroy
    render json: { deleted: true }
  end

  private

  def load_paper
    @paper = Paper.where(user: @current_user).find(params[:id])
  end
end
