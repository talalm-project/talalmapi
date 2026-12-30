class Provider
  def initialize(config, key)
    raise ApiError.new({ model_settings: ["Configure this endpoint in Settings."] }, 503) unless config
    @config = config
    @context = RubyLLM.context do |llm|
      llm.talalm_endpoint = config.fetch("endpoint")
      llm.talalm_api_key = key
      llm.connect_timeout = 5
      llm.request_timeout = 120
      llm.max_retries = 0
      llm.log_bodies = false
      llm.redact_error_messages = true
    end
  end

  private

  def request
    yield @context, { provider: :talalm, model: @config.fetch("model"), assume_model_exists: true }
  rescue RubyLLM::ConnectionError => error
    raise ApiError.new({ message: "Provider timed out." }, 504) if error.timeout?
    raise ApiError.new({ message: "Provider unavailable." }, 502)
  rescue RubyLLM::Error => error
    provider_error!(error.response) if error.response && !error.response.success?
    invalid_response!
  end

  def provider_error!(response)
    raise ApiError.new({ message: "Provider returned HTTP #{response.status}." }, 502)
  end

  def invalid_response!
    raise ApiError.new({ message: "Invalid provider response." }, 502)
  end
end
