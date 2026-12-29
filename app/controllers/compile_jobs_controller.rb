class CompileJobsController < AuthenticatedController
  before_action :load_jobs

  def index
    render json: { records: @jobs.order(created_at: :desc) }
  end

  def show
    render json: @jobs.find(params[:id])
  end

  def pdf
    job = @jobs.where(status: "success").find(params[:id])
    send_data Storage.read(job.output_pdf_key), type: "application/pdf", filename: "output.pdf"
  end

  private

  def load_jobs
    @jobs = Paper.where(user: @current_user).find(params[:paper_id]).compile_jobs
  end
end
