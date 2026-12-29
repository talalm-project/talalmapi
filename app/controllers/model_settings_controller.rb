class ModelSettingsController < AuthenticatedController
  before_action :authorize_admin!, except: :show
  before_action :reject_selection!, only: %i[infer embed]

  def show
    render json: ModelSetting.current.payload(admin: @current_user.admin?)
  end

  def update
    render json: ModelSettings::Save.new(@current_user, input).execute!
  end

  def infer
    render json: Inference.new(ModelSetting.current).call(Inference.messages(input), input.fetch("options", {}),
      system: ENV.fetch("INFERENCE_SYSTEM_PROMPT", "Respond using Markdown."))
  end

  def embed
    vector = Embeddings.for(ModelSetting.current).vector(input["prompt"] || input["input"])
    render json: { embedding: vector, dimensions: vector.length }
  end

  def generate_embeddings
    file = Upload.new(params[:file])
    render json: { records: Document.new(file.name, file.bytes).records(ModelSetting.current).map { |record| record.except(:chunk_index) } }
  end
end
